import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';
import { createRequire } from 'node:module';
import { mkdir } from 'node:fs/promises';
import { resolve } from 'node:path';
import { frontendServer } from './server.mjs';
const require = createRequire(import.meta.url);
let browser, server;
const themeEvidence = process.env.DG_THEME_EVIDENCE;
before(async () => {
  server = await frontendServer();
  browser = await chromium.launch({
    executablePath: process.env.CHROME_PATH || undefined,
    args: ['--no-sandbox', '--disable-dev-shm-usage'],
  });
  if (themeEvidence) await mkdir(themeEvidence, { recursive: true });
});
after(async () => {
  await browser?.close();
  await server?.close();
});
const branch = { id: 1, nombre: 'Centro', activo: true };
const person = {
  empleado_id: 15,
  usuario_id: 21,
  numero_empleado: 'EMP-00015',
  nombre: 'Ana',
  apellido: 'López',
  puesto: 'Caja',
  sucursal_id: 1,
  sucursal: 'Centro',
  estado: 'PENDIENTE',
  email: 'ana@example.org',
  creado: '2026-11-20',
  bienvenida_vista: null,
};
const dashboard = {
  ventas_dia: 0,
  ingresos_mes: '0',
  pedidos_pendientes: 0,
  alertas_inventario: 0,
  productos_mas_vendidos: [],
  productos_activos: 0,
  clientes_registrados: 0,
  sucursales_activas: 1,
};
async function setup(t, role = 1, override = () => undefined, width = 1280) {
  const page = await browser.newPage({ viewport: { width, height: 840 }, reducedMotion: 'reduce' });
  t.after(() => page.close());
  page.setDefaultTimeout(4200);
  const calls = [],
    errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  t.after(() => assert.deepEqual(errors, []));
  await page.route('**/api/**', async (route) => {
    const req = route.request(),
      path = new URL(req.url()).pathname.slice(4);
    calls.push({ path, method: req.method(), body: req.postData(), headers: req.headers() });
    const fake = {
      '/auth/login': {
        access_token:
          'test.' +
          Buffer.from(JSON.stringify({ exp: Math.floor(Date.now() / 1000) + 1800 })).toString(
            'base64url',
          ) +
          '.test',
        token_type: 'bearer',
      },
      '/auth/me': {
        id: role,
        rol_id: role,
        permisos: role === 2 ? ['vender', 'operar_caja'] : [],
        nombre: 'Prueba',
        apellido: 'Local',
        email: 'qa@example.org',
        activo: true,
        sucursal_id: role === 2 ? 1 : null,
        cliente_id: null,
      },
      '/pos/sesiones/activa': null,
      '/pos/catalogo': [],
      '/pos/categorias': [],
      '/ventas': { ventas: [], total: 0 },
      '/reportes/dashboard': dashboard,
      '/reportes/canales': {},
      '/reportes/ventas': [],
      '/productos': { productos: [], total: 0 },
      '/categorias': { categorias: [branch], total: 1 },
      '/sucursales': { sucursales: [branch, { ...branch, id: 2, nombre: 'Norte' }] },
      '/inventarios': { inventarios: [] },
      '/pagos/metodos': [],
      '/empleado/bienvenida': { pendiente: false },
      '/administracion/solicitudes': [person],
      '/administracion/solicitudes/15/historial': [],
      '/administracion/identidad': null,
      '/administradores': { items: [], total: 0 },
      '/empleados': { items: [], total: 0 },
    };
    const custom = await override({ path, req, route, calls });
    if (custom === true) return;
    const value = custom ?? {
      status: Object.hasOwn(fake, path) ? 200 : 404,
      json:
        fake[path] ??
        (Object.hasOwn(fake, path) ? null : { detail: 'Ruta de prueba sin respuesta' }),
    };
    await route
      .fulfill({
        status: value.status ?? 200,
        contentType: 'application/json',
        body: JSON.stringify(value.json),
      })
      .catch(() => {});
  });
  return { page, calls };
}
async function login(page) {
  await page.goto(server.url + '/login');
  await page.locator('#email').fill('qa@example.org');
  await page.locator('#password').fill('password-de-prueba');
  await page.getByRole('button', { name: 'Iniciar sesión' }).click();
}
async function nav(p, name) {
  await p.locator('aside').getByRole('link', { name, exact: true }).click();
}
async function visible(l) {
  await l.first().waitFor({ state: 'visible' });
}
function themeToken(page, token) {
  return page.locator('html').evaluate((element, name) => getComputedStyle(element).getPropertyValue(name).trim(), token);
}

async function axe(p) {
  await p.emulateMedia({ reducedMotion: 'reduce' });

  await p.evaluate(async () => {
    await document.fonts.ready;

    await new Promise((resolve) =>
      requestAnimationFrame(() =>
        requestAnimationFrame(resolve),
      ),
    );
  });

  await p.addScriptTag({
    path: require.resolve('axe-core/axe.min.js'),
  });

  const findings = await p.evaluate(async () => {
    const result = await window.axe.run(document, {
      runOnly: ['wcag2a', 'wcag2aa', 'wcag21aa'],
    });

    return result.violations.flatMap((violation) =>
      violation.nodes.map((node) => ({
        rule: violation.id,
        impact: violation.impact,
        target: node.target,
        details: node.failureSummary,
      })),
    );
  });

  assert.deepEqual(findings, []);
}
test('Guard sin sesión y rechazo de cliente por el perfil real de la sesión', async (t) => {
  const { page } = await setup(t, 3);
  await page.goto(server.url + '/admin/requests');
  await page.waitForURL('**/login');
  await login(page);
  await visible(page.getByRole('alert').filter({ hasText: 'reservado' }));
  assert.match(page.url(), /login$/);
});
test('Alta de producto: skeleton, validación, sucursales, 409, clave de reintento y confirmación', async (t) => {
  let attempts = 0,
    unlock;
  const pending = new Promise((r) => (unlock = r));
  let hold = false;
  const { page, calls } = await setup(t, 1, async ({ path, req }) => {
    if (hold && path === '/categorias') await pending;
    if (path === '/administracion/productos') {
      attempts++;
      return attempts === 1
        ? { status: 409, json: { detail: 'Conflicto de prueba' } }
        : {
            json: {
              producto: { id: 24, sku: 'PROD-00024', nombre: 'Concha' },
              inventarios: JSON.parse(req.postData()).inventarios,
            },
          };
    }
  });
  await login(page);
  await nav(page, 'Productos');
  await visible(page.getByText('Sin resultados en productos'));
  hold = true;
  await page.getByRole('button', { name: 'Nuevo producto' }).click();
  await visible(page.locator('dg-skeleton'));
  unlock();
  await page.getByRole('button', { name: 'Guardar producto' }).click();
  assert.equal(attempts, 0);
  await page.locator('input[formcontrolname=nombre]').fill('Concha');
  await page.getByLabel('Precio (MXN)').fill('18.00');
  await page.locator('select[formcontrolname="categoria_id"]').selectOption({ label: 'Centro' });
  await page.locator('select[formcontrolname=sucursal_id]').selectOption({ label: 'Centro' });
  await page.getByRole('button', { name: 'Agregar sucursal' }).click();
  await page.locator('select[formcontrolname=sucursal_id]').nth(1).selectOption({ label: 'Norte' });
  await page.getByLabel('Existencias iniciales').first().fill('50');
  await page.getByRole('button', { name: 'Guardar producto' }).click();
  await visible(page.locator('.toast.warning'));
  assert.equal(await page.getByLabel('Nombre *', { exact: true }).inputValue(), 'Concha');
  await page.getByRole('button', { name: 'Guardar producto' }).click();
  await visible(page.locator('.toast.success'));
  const sent = calls.filter((c) => c.path === '/administracion/productos');
  assert.equal(sent.length, 2);
  assert.equal(sent[0].headers['idempotency-key'], sent[1].headers['idempotency-key']);
  assert.equal(JSON.parse(sent[1].body).inventarios.length, 2);
  assert.ok(sent[1].headers.authorization.startsWith('Bearer '));
  await visible(page.getByText('SKU asignado'));
  const box = await page.locator('.toast-stack').boundingBox();
  assert.ok(box.y + box.height > 800 && box.y + box.height <= 840);
  const green = await page
    .locator('.toast.success')
    .evaluate((e) => getComputedStyle(e).getPropertyValue('--tone').trim());
  assert.equal(green, await themeToken(page, '--positive'));
  await page.locator('.toast.success button').click();
  await page.locator('.toast.success').waitFor({ state: 'detached' });
});
test('Móvil y tablet: menú por teclado, formularios, sin desbordamiento y accesibilidad', async (t) => {
  const { page } = await setup(t, 1, () => undefined, 390);
  await login(page);
  await visible(page.getByRole('heading', { name: /^Hola,/ }));
  for (const width of [390, 768]) {
    await page.setViewportSize({ width, height: 840 });
    await page.getByRole('button', { name: 'Abrir navegación administrativa' }).press('Enter');
    await page.getByRole('dialog').getByRole('link', { name: 'Administradores' }).click();
    await visible(page.getByText('Sin cuentas para esta consulta.'));
    assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
    await axe(page);
  }
});
test('Error 403 conserva la sesión y 401 fuerza un nuevo login', async (t) => {
  let code = 403;
  const { page } = await setup(t, 1, ({ path }) =>
    path === '/administradores' ? { status: code, json: { detail: 'Acceso denegado' } } : undefined,
  );
  await login(page);
  await nav(page, 'Administradores');
  await visible(page.locator('.toast.warning'));
  code = 401;
  await page.getByRole('button', { name: 'Reintentar' }).click();
  await page.waitForURL('**/login');
  await visible(page.locator('.toast.info'));
});
test('Toasts de error persistentes: deduplicación, límite visible y cola', async (t) => {
  let detail = 'Incidencia 1';
  const { page } = await setup(t, 1, ({ path }) =>
    path === '/administradores' ? { status: 422, json: { detail } } : undefined,
  );
  await login(page);
  await nav(page, 'Administradores');
  const retry = page.getByRole('button', { name: 'Reintentar' });
  await visible(page.locator('.toast.error'));
  await retry.click();
  await visible(retry);
  assert.equal(await page.locator('.toast.error').count(), 1);
  for (let i = 2; i <= 4; i++) {
    detail = 'Incidencia ' + i;
    await retry.click();
    await visible(page.locator('main [role=alert]').filter({ hasText: detail }));
  }
  assert.equal(await page.locator('.toast.error').count(), 3);
  assert.equal(await page.locator('.toast.error i').count(), 0);
  assert.equal(
    await page
      .locator('.toast.error')
      .first()
      .evaluate((e) => getComputedStyle(e).getPropertyValue('--tone').trim()),
    await themeToken(page, '--negative'),
  );
  await page.locator('.toast.error button').first().click();
  await visible(page.locator('.toast.error').filter({ hasText: 'Incidencia 4' }));
  assert.equal(await page.locator('.toast.error').count(), 3);
});
test('Fotografía: selección inválida, multipart, reemplazo y retiro con ID de recibo', async (t) => {
  const product = {
    id: 4,
    sku: 'PROD-00004',
    nombre: 'Concha',
    precio: '18.00',
    activo: true,
    categoria_id: 1,
    imagen_url: null,
  };
  const { page, calls } = await setup(t, 1, ({ path, req }) => {
    if (path === '/productos') return { json: { productos: [product], total: 1 } };
    if (path === '/productos/4') return { json: product };
    if (path.endsWith('/4/imagen') && req.method() === 'PUT') {
      product.imagen_url = '/images/atelier.webp';
      return { json: { producto_id: 4, imagen_id: 19, url: product.imagen_url } };
    }
    if (path.endsWith('/4/imagenes/19')) return { json: { retirada: true } };
  });
  await login(page);
  await nav(page, 'Productos');
  await page.getByRole('button', { name: 'Concha', exact: true }).click();
  const file = page.locator('input[type=file]');
  await file.setInputFiles({
    name: 'no.txt',
    mimeType: 'text/plain',
    buffer: Buffer.from('invalido'),
  });
  await visible(page.getByText('Selecciona una imagen válida de hasta 5 MiB.'));
  assert.ok(await page.getByRole('button', { name: 'Guardar fotografía' }).isDisabled());
  await file.setInputFiles({
    name: 'danada.webp', mimeType: 'image/webp', buffer: Buffer.from('invalido'),
  });
  await visible(page.getByText('No se pudo leer la imagen. Selecciona otra fotografía.'));
  assert.ok(await page.getByRole('button', { name: 'Guardar fotografía' }).isDisabled());
  await file.setInputFiles({
    name: 'grande.webp', mimeType: 'image/webp', buffer: Buffer.alloc(5 * 1024 * 1024 + 1),
  });
  await visible(page.getByText('Selecciona una imagen válida de hasta 5 MiB.'));
  const png = Buffer.from(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/w8AAgMBgLmFuXcAAAAASUVORK5CYII=',
    'base64',
  );
  await file.setInputFiles({ name: 'concha.png', mimeType: 'image/png', buffer: png });
  await visible(page.getByAltText('Vista previa de la fotografía'));
  const jpeg = Buffer.from(await page.evaluate(() =>
    document.createElement('canvas').toDataURL('image/jpeg').split(',')[1]), 'base64');
  for (const extension of ['jpg', 'jpeg']) {
    await file.setInputFiles({ name: 'concha.' + extension, mimeType: 'image/jpeg', buffer: jpeg });
    await visible(page.getByAltText('Vista previa de la fotografía'));
  }
  await file.setInputFiles('public/images/atelier.webp');
  const preview = page.getByAltText('Vista previa de la fotografía');
  await visible(preview);
  assert.ok(await preview.evaluate(async (image) => {
    await image.decode();
    return image.naturalWidth > 0;
  }));
  await page.getByRole('button', { name: 'Guardar fotografía' }).click();
  await visible(page.getByRole('button', { name: 'Retirar fotografía' }));
  const put = calls.find((c) => c.method === 'PUT');
  assert.equal(put.path, '/administracion/productos/4/imagen');
  assert.match(put.headers['content-type'], /^multipart\/form-data; boundary=/);
  assert.ok(put.headers['idempotency-key']);
  await page.getByRole('button', { name: 'Retirar fotografía' }).click();
  await page.getByRole('button', { name: 'Retirar', exact: true }).click();
  await visible(page.getByText('Fotografía retirada'));
  assert.equal(
    calls.filter((c) => c.method === 'DELETE' && c.path.endsWith('/4/imagenes/19')).length,
    1,
  );
});
test('Inventario de sucursal: entrada confirmada, movimiento y saldo devuelto', async (t) => {
  const product = { id: 4, nombre: 'Concha', sku: 'PROD-00004', activo: true };
  let stock = {
    id: 7,
    sucursal_id: 1,
    producto_id: 4,
    cantidad: 2,
    stock_minimo: 3,
    updated_at: '2026-11-20T12:00:00Z',
  };
  const { page, calls } = await setup(t, 1, ({ path, req }) => {
    if (path === '/productos') return { json: { productos: [product], total: 1 } };
    if (path === '/inventarios') return { json: { inventarios: [stock] } };
    if (path === '/inventarios/7') return { json: stock };
    if (path === '/inventarios/7/movimientos') return { json: { movimientos: [] } };
    if (path === '/inventario-operativo/7/movimiento') {
      stock = { ...stock, cantidad: stock.cantidad + req.postDataJSON().cantidad };
      return { json: { inventario_id: 7, tipo: 'entrada', confirmado: true } };
    }
  });
  await login(page);
  await nav(page, 'Inventario');
  await page.getByRole('button', { name: 'Ver inventario de Concha, Centro' }).click();
  await page.getByRole('button', { name: 'Registrar entrada' }).click();
  await page.getByLabel('Cantidad').fill('9');
  await page.getByRole('button', { name: 'Revisar operación' }).click();
  await page.getByRole('dialog').getByRole('button', { name: 'Registrar entrada' }).click();
  await visible(page.getByText('Inventario actualizado'));
  await visible(page.getByText('11 unidades'));
  const movement = calls.filter((c) => c.path.includes('inventario-operativo'));
  assert.equal(movement.length, 1);
  assert.equal(JSON.parse(movement[0].body).tipo, 'entrada');
  assert.ok(movement[0].headers['idempotency-key']);
});
test('Avisos temporales: pausa por foco, duración restante y colores ámbar y azul', async (t) => {
  let status = 409;
  const { page } = await setup(t, 1, ({ path }) =>
    path === '/administradores'
      ? { status, json: { detail: 'Inventario insuficiente' } }
      : undefined,
  );
  await login(page);
  await page.clock.install();
  await nav(page, 'Administradores');
  const warn = page.locator('.toast.warning');
  await visible(warn);
  assert.equal(
    await warn.evaluate((e) => getComputedStyle(e).getPropertyValue('--tone').trim()),
    await themeToken(page, '--warning'),
  );
  await warn.getByRole('button').focus();
  await page.clock.fastForward(9000);
  assert.ok(await warn.isVisible());
  await page.getByRole('button', { name: 'Reintentar' }).focus();
  await page.mouse.move(2, 2);
  await page.clock.runFor(7000);
  await warn.waitFor({ state: 'detached' });
  status = 401;
  await page.getByRole('button', { name: 'Reintentar' }).click();
  await visible(page.locator('.toast.info'));
  assert.equal(
    await page
      .locator('.toast.info')
      .evaluate((e) => getComputedStyle(e).getPropertyValue('--tone').trim()),
    await themeToken(page, '--info'),
  );
});
test('Alta con imagen y stock: un envío multipart reúne fotografía y datos de producto', async (t) => {
  const { page, calls } = await setup(t, 1, ({ path }) =>
    path === '/administracion/productos/con-imagen'
      ? {
          json: {
            producto: { id: 5, sku: 'PROD-00005', nombre: 'Pan' },
            inventarios: [{ id: 4, sucursal_id: 1, cantidad: 7, stock_minimo: 2 }],
            producto_id: 5,
            imagen_id: 8,
            url: '/brand.svg',
          },
        }
      : undefined,
  );
  await login(page);
  await nav(page, 'Productos');
  await page.getByRole('button', { name: 'Nuevo producto' }).click();
  await page.locator('input[formcontrolname=nombre]').fill('Pan');
  await page.getByLabel('Precio (MXN)').fill('25.50');
  await page.locator('select[formcontrolname="categoria_id"]').selectOption({ label: 'Centro' });
  await page.locator('select[formcontrolname=sucursal_id]').selectOption({ label: 'Centro' });
  await page.getByLabel('Existencias iniciales').fill('7');
  await page.getByLabel('Stock mínimo').fill('2');
  await page.locator('input[type=file]').setInputFiles({
    name: 'pan.png',
    mimeType: 'image/png',
    buffer: Buffer.from(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/w8AAgMBgLmFuXcAAAAASUVORK5CYII=',
      'base64',
    ),
  });
  await page.getByRole('button', { name: 'Guardar producto' }).click();
  await visible(page.getByText('PROD-00005', { exact: true }));
  const uploads = calls.filter((c) => c.path === '/administracion/productos/con-imagen');
  assert.equal(uploads.length, 1);
  assert.match(uploads[0].body, /name="archivo"; filename="pan.png"/);
  assert.match(uploads[0].body, /name="datos"/);
  assert.match(uploads[0].body, /"existencias_iniciales":7/);
  assert.equal(calls.filter((c) => c.path === '/administracion/productos').length, 0);
});
test('Sucursal cercana y ventas vencidas: consulta por coordenadas y confirmación de mantenimiento', async (t) => {
  const { page, calls } = await setup(t, 1, ({ path }) =>
    path === '/sucursales-cercanas'
      ? { json: [{ id: 1, nombre: 'Centro', distancia_km: 3.4, tipo_distancia: 'Geodésica' }] }
      : path === '/ventas'
        ? { json: { ventas: [], total: 0 } }
        : path === '/ventas/expirar'
          ? { json: { ventas_canceladas: [11, 12] } }
          : undefined,
  );
  await login(page);
  await nav(page, 'Sucursales');
  await page.getByText('Sucursales cercanas a una ubicación').click();
  await page.getByLabel('Latitud').fill('20.5');
  await page.getByLabel('Longitud').fill('-90');
  await page.getByRole('button', { name: 'Consultar distancia' }).click();
  await visible(page.getByText(/Centro · 3.4 km/));
  await nav(page, 'Ventas');
  await page.getByRole('button', { name: 'Revisar ventas vencidas' }).click();
  assert.equal(calls.filter((c) => c.path === '/ventas/expirar').length, 0);
  await page.getByRole('button', { name: 'Revisar y cancelar' }).click();
  await visible(page.getByText('2 ventas canceladas.'));
  assert.equal(calls.filter((c) => c.path === '/ventas/expirar').length, 1);
});
test('Recorrido móvil administrativo: 15 módulos, teclado, contenido y ancho disponible', async (t) => {
  const extra = {
    '/roles': { roles: [] },
    '/usuarios': { items: [], total: 0 },
    '/clientes': { items: [], total: 0 },
    '/ventas': { ventas: [], total: 0 },
    '/pedidos': { pedidos: [], total: 0 },
    '/pagos': { pagos: [], total: 0 },
    '/tickets': [],
    '/facturas': [],
  };
  const { page } = await setup(
    t,
    1,
    ({ path }) => (Object.hasOwn(extra, path) ? { json: extra[path] } : undefined),
    390,
  );
  await login(page);
  await visible(page.getByRole('heading', { name: /^Hola,/ }));
  for (const name of [
    'Productos',
    'Categorías',
    'Sucursales',
    'Inventario',
    'Empleados',
    'Clientes',
    'Administradores',
    'Pedidos',
    'Ventas',
    'Pagos',
    'Tickets',
    'Facturas',
    'Reportes',
    'Mi perfil',
    'Identidad empresarial',
  ]) {
    await page.getByRole('button', { name: 'Abrir navegación administrativa' }).press('Enter');
    await page.getByRole('dialog').getByRole('link', { name, exact: true }).click();
    await visible(page.locator('main#admin-content'));

    const activeLink = page.locator(
      '#admin-sidebar a[aria-current="page"]'
    ).and(
      page.locator('#admin-sidebar a').filter({
        has: page.locator('.nav-label').getByText(name, { exact: true })
      })
    );

    await activeLink.waitFor({ state: 'attached' });

    assert.equal(await activeLink.getAttribute('aria-label'), name);

    const expectedPath = await activeLink.getAttribute('href');

    assert.equal(new URL(page.url()).pathname, expectedPath);

    await page.getByRole('dialog').waitFor({ state: 'hidden' });

    await page.waitForFunction(() => {
      const main = document.querySelector('main#admin-content');
      return !!main && main.innerText.trim().length > 0;
    });
    await page.waitForFunction(() => document.querySelectorAll('main dg-skeleton').length === 0);
    assert.ok(
      await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth),
      name + ' desborda la pantalla',
    );
    assert.equal(await page.locator('.toast.error').count(), 0, name);
  }
});
test('Accesibilidad de acceso y POS móvil y escritorio con axe-core', async (t) => {
  const { page } = await setup(t, 2, () => undefined, 390);
  await page.goto(server.url + '/login');
  await axe(page);
  await login(page);
  if (!(await page.locator('#employee-navigation').isVisible()) ||
    await page.locator('button.mobile-menu').isVisible()) {
    await page.locator('button.mobile-menu').click();
  }

  await page.locator('#employee-navigation')
    .getByRole('link', { name: 'Punto de venta', exact: true })
    .click();
  await visible(page.locator('.tiles'));
  for (const width of [390, 1280]) {
    await page.setViewportSize({ width, height: 840 });
    assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
    await axe(page);
  }
});
test('Autenticación reciente exige la misma cuenta y una segunda confirmación de escritura', async (t) => {
  const operator = {
    id: 1,
    rol_id: 1,
    nombre: 'Prueba',
    apellido: 'Local',
    email: 'qa@example.org',
    activo: true,
  };
  let attempts = 0;
  const { page, calls } = await setup(t, 1, ({ path, req }) => {
    if (path === '/auth/login')
      return {
        json: {
          access_token:
            'test.' +
            Buffer.from(JSON.stringify({ exp: Math.floor(Date.now() / 1000) + 1800 })).toString(
              'base64url',
            ) +
            '.test',
          token_type: 'bearer',
          perfil: operator,
        },
      };
    if (path === '/administradores' && req.method() === 'POST')
      return ++attempts === 1
        ? { status: 403, json: { detail: 'Vuelve a iniciar sesión para confirmar la operación' } }
        : {
            status: 201,
            json: {
              ...req.postDataJSON(),
              usuario_id: 17,
              estado: 'PENDIENTE_ACTIVACION',
              activacion: {
                codigo: 'ABCD-1234-ABCD-1234-ABCD-1234-ABCD-1234',
                expira_en: '2030-01-01T12:00:00Z',
              },
            },
          };
  });
  await login(page);
  await nav(page, 'Administradores');
  await page.getByRole('button', { name: 'Registrar administrador' }).click();
  const account = page.getByRole('dialog', { name: 'Registrar administrador' });
  await account.getByLabel('Nombre', { exact: true }).fill('María');
  await account.getByLabel('Apellido').fill('García');
  await account.getByLabel('Nombre de usuario').fill('maria.local');
  await account.getByRole('button', { name: 'Registrar administrador' }).click();
  const challenge = page.getByRole('dialog', { name: 'Confirma tu identidad' });
  await challenge.getByLabel('Contraseña de tu cuenta').fill('password-de-prueba');
  await challenge.getByRole('button', { name: 'Confirmar identidad' }).click();
  await challenge.waitFor({ state: 'hidden' });
  assert.equal(attempts, 1);
  await account.getByRole('button', { name: 'Registrar administrador' }).click();
  await visible(page.getByRole('heading', { name: 'Código de entrega personal' }));
  assert.equal(attempts, 2);
  assert.equal(calls.filter((x) => x.path === '/auth/login').length, 2);
  const stored = await page.evaluate(() => JSON.stringify([localStorage, sessionStorage]));
  assert.ok(!stored.includes('ABCD-1234'));
  assert.ok(!stored.includes('password-de-prueba'));
});
test('La caducidad del JWT cierra el portal sin esperar otra petición', async (t) => {
  const { page } = await setup(t);
  await page.clock.install();
  await login(page);
  await page.waitForURL('**/admin/dashboard');
  await page.clock.fastForward(31 * 60 * 1000);
  await page.waitForURL('**/login');
  await visible(page.getByText('Tu sesión venció. Ingresa de nuevo para continuar.'));
  await page.goto(server.url + '/employee/pos');
  await page.waitForURL('**/login');
});

test('Un repartidor solo consulta entregas asignadas y el guard protege el POS', async (t) => {
  const item = {
    pedido_id: 12,
    folio: 'PED-12',
    estado: 'LISTO_PARA_ENVIO',
    modalidad: 'DOMICILIO',
    metodo: 'CONTRA_ENTREGA',
    estado_pago: 'PENDIENTE',
    total: '80.00',
    envio: '10',
    productos: [],
    historial: [],
    domicilio: { destinatario: 'Cliente de prueba' },
    ticket_id: null,
    cambio: null,
  };
  const { page, calls } = await setup(t, 2, ({ path, req }) => {
    if (path === '/auth/me')
      return {
        json: {
          id: 2,
          rol_id: 2,
          activo: true,
          nombre: 'Ruta',
          apellido: 'Local',
          sucursal_id: 1,
          permisos: ['repartir'],
        },
      };
    if (path === '/reparto/asignadas') return { json: [item] };
    if (path === '/reparto/asignadas/12/estado') {
      assert.deepEqual(req.postDataJSON(), { estado: 'EN_CAMINO' });
      item.estado = 'EN_CAMINO';
      return { json: { estado: item.estado } };
    }
  });
  await login(page);
  await page.waitForURL('**/empleado/deliveries');
  assert.equal(await page.getByRole('link', { name: 'Punto de venta' }).count(), 0);
  await page.evaluate(() => {
    history.pushState(null, '', '/empleado/pos');
    dispatchEvent(new PopStateEvent('popstate'));
  });
  await page.waitForURL('**/empleado/deliveries');
  assert.equal(
    calls.some((c) => c.path === '/pos/catalogo'),
    false,
  );
  if (!(await page.locator('#employee-navigation').isVisible()) ||
    await page.locator('button.mobile-menu').isVisible()) {
    await page.locator('button.mobile-menu').click();
  }

  await page.locator('#employee-navigation')
    .getByRole('link', { name: 'Mis entregas', exact: true })
    .click();
  await page.getByRole('button', { name: /PED-12/ }).click();
  await page.getByLabel('Siguiente estado').selectOption('EN_CAMINO');
  await page.getByRole('button', { name: 'Actualizar estado' }).click();
  await page.getByRole('dialog').getByRole('button', { name: 'Confirmar', exact: true }).click();
  await visible(page.getByRole('button', { name: /PED-12.*En camino/ }));
});
test('Administración guarda cobertura, horarios y tarifas por sucursal', async (t) => {
  let saved;
  const { page } = await setup(t, 1, ({ path, req }) => {
    if (path === '/administracion/sucursales/1/reparto') {
      if (req.method() === 'PUT') saved = req.postDataJSON();
      return {
        json: saved ?? {
          habilitada: false,
          max_km: null,
          minimo: null,
          gratis_desde: null,
          contra_entrega: false,
          zona_horaria: 'America/Merida',
          tarifas: [],
          horarios: [],
        },
      };
    }
  });
  await login(page);
  await nav(page, 'Cobertura y tarifas');
  await page.getByLabel('Sucursal', { exact: true }).selectOption({ label: 'Centro' });
  await page.getByLabel('Reparto habilitado').check();
  await page.getByLabel('Distancia máxima (km)').fill('3');
  await page.getByRole('button', { name: 'Agregar horario' }).click();
  await page.getByLabel('Desde', { exact: true }).fill('09:00');
  await page.getByLabel('Hasta', { exact: true }).fill('18:00');
  await page.getByRole('button', { name: 'Agregar tramo' }).click();
  await page.getByLabel('Hasta (km)').fill('3');
  await page.getByLabel('Tarifa MXN').fill('25');
  await page.getByRole('button', { name: 'Guardar configuración' }).click();
  await page.getByRole('dialog').getByRole('button', { name: 'Confirmar', exact: true }).click();
  await visible(page.getByText('Configuración guardada.'));
  assert.deepEqual(saved.tarifas, [{ desde: '0', hasta: '3', tarifa: '25' }]);
  assert.equal(saved.horarios[0].dia, 0);
  assert.equal(saved.gratis_desde, null);
});

test('Asignación y auditoría validan antes de enviar y muestran datos legibles', async (t) => {
  const { page, calls } = await setup(t, 1, ({ path, req }) => {
    if (path === '/productos') return { json: { productos: [{ id: 7, nombre: 'Pastel' }], total: 1 } };
    if (path === '/pos/sucursales/1/productos/7' && req.method() === 'PUT') return { json: {} };
    if (path === '/ventas/41/historial')
      return { json: [{
        id: 1, estado: 'CONFIRMADA', motivo: 'Cobro registrado', usuario_id: null,
        created_at: '2026-11-28T18:00:00Z',
      }] };
  });
  const sent = (path) => calls.filter((call) => call.path === path).length;
  await login(page);
  await nav(page, 'Asignación de catálogo');
  await page.getByRole('button', { name: 'Aplicar', exact: true }).click();
  await visible(page.getByText('Selecciona un producto.'));
  assert.equal(await page.getByRole('dialog').count(), 0);
  await page.locator('select[name=product]').selectOption({ label: 'Pastel' });
  await page.locator('select[name=branch]').selectOption({ label: 'Centro' });
  await page.getByRole('button', { name: 'Aplicar', exact: true }).click();
  await page.getByRole('dialog').getByRole('button', { name: 'Confirmar', exact: true }).click();
  await visible(page.getByText('Asignación actualizada.'));
  assert.equal(sent('/pos/sucursales/1/productos/7'), 1);

  await nav(page, 'Auditoría');
  await page.getByRole('button', { name: 'Consultar historial' }).click();
  await visible(page.getByText('Ingresa el ID del registro.'));
  await page.getByLabel('ID del registro').fill('41');
  await page.getByRole('button', { name: 'Consultar historial' }).click();
  await visible(page.getByRole('heading', { name: 'Ventas #41' }));
  await visible(page.getByText('Confirmada', { exact: true }));
  await visible(page.getByText('Cobro registrado', { exact: true }));
  assert.equal(sent('/ventas/41/historial'), 1);
});

test('Recuperar POS conserva importe y reenvía el mismo cuerpo y clave hasta confirmar ticket', async (t) => {
  const key = 'dg.sale.v32.2.1';
  let attempts = 0;
  const { page, calls } = await setup(t, 2, async ({ path, route }) => {
    if (path === '/pos/sesiones/activa') return { json: { id: 1 } };
    if (path === '/pagos/metodos') return { json: [{ id: 1, codigo: 'EFECTIVO', nombre: 'Efectivo' }] };
    if (path === '/pos/catalogo') return { json: [{
      id: 1, nombre: 'Pastel', sku: 'PROD-00001', precio: '413.00', cantidad: 8, categoria_id: 1,
    }] };
    if (path !== '/pos/checkout') return;
    if (++attempts === 1) return { status: 503, json: { detail: 'Resultado incierto' } };
    if (attempts === 2) {
      await route.abort('connectionreset');
      return true;
    }
    return {
      status: 201,
      json: {
        id: 9, numero_ticket: 'T-9', cambio: '87.00', efectivo_recibido: '500.00',
        venta: { total: '413.00', detalles: [] },
        pagos: [{ id: 19, metodo_pago_id: 1, estado: 'APROBADO' }],
        metodos: { 1: 'Efectivo' },
      },
    };
  });
  await login(page);
  await page.waitForURL('**/empleado/pos');
  await page.getByRole('button', { name: 'Agregar Pastel' }).click();
  await page.getByRole('button', { name: /^Cobrar/ }).click();
  const received = page.locator('#received');
  const confirm = page.getByRole('button', { name: /Confirmar cobro/ });
  await received.fill('1,2,3');
  assert.ok(await confirm.isDisabled());
  assert.equal(await received.getAttribute('aria-invalid'), 'true');
  assert.equal(attempts, 0);
  await page.getByRole('button', { name: /Importe exacto/ }).click();
  await page.waitForFunction(() => document.querySelector('#received')?.value === '413.00');
  assert.equal(await received.inputValue(), '413.00');
  await page.getByRole('button', { name: 'Limpiar', exact: true }).click();
  await page.waitForFunction(() => document.querySelector('#received')?.value === '');
  assert.equal(await received.inputValue(), '');
  await received.fill('412.99');
  assert.ok(await confirm.isDisabled());
  await received.fill('500,00');
  await visible(page.getByText('Cambio a entregar'));
  assert.match(await page.locator('.change-amount').innerText(), /87\.00/);
  await confirm.click();
  await visible(page.getByText('Consulta el estado antes de reintentar.', { exact: false }));
  assert.equal(await page.getByText('¡Pago confirmado!').count(), 0);
  const intent = await page.evaluate((k) => JSON.parse(sessionStorage.getItem(k)), key);
  assert.equal(intent.quotedTotal, '413.00');
  assert.match(intent.key, /^[\da-f-]{36}$/i);
  assert.deepEqual(intent.body, {
    sesion_id: 1,
    compra: { productos: [{ producto_id: 1, cantidad: 1 }] },
    metodo: 'EFECTIVO',
    efectivo_recibido: '500.00',
  });
  await page.reload();
  await login(page);
  await visible(page.getByText('Importe de la operación'));
  assert.match(await page.locator('.processing-amount strong').innerText(), /413\.00/);
  assert.equal(await received.count(), 0);
  const recover = page.getByRole('button', { name: 'Recuperar cobro' });
  await recover.click();
  await visible(page.getByText(/No se pudo conectar con el servidor/));
  assert.deepEqual(await page.evaluate((k) => JSON.parse(sessionStorage.getItem(k)), key), intent);
  await recover.evaluate((button) => {
    button.click();
    button.click();
  });
  await visible(page.getByText('Ticket T-9'));
  assert.equal(await page.getByText('Ticket T-9').count(), 1);
  assert.equal(await recover.count(), 0);
  assert.equal(await page.evaluate((k) => sessionStorage.getItem(k), key), null);
  const requests = calls.filter((call) => call.path === '/pos/checkout');
  assert.equal(requests.length, 3);
  for (const request of requests) {
    assert.equal(request.headers['idempotency-key'], intent.key);
    assert.deepEqual(JSON.parse(request.body), intent.body);
  }
  t.diagnostic(JSON.stringify({
    storageKey: key,
    key: intent.key,
    quotedTotal: intent.quotedTotal,
    originalBody: JSON.parse(requests[0].body),
    recoveredBodies: requests.slice(1).map((request) => JSON.parse(request.body)),
    receipt: { ticket: 'T-9', received: '500.00', total: '413.00', change: '87.00' },
  }));
});

test('POS aísla la recuperación por cuenta y sucursal y bloquea efectivo persistido inválido', async (t) => {
  const { page, calls } = await setup(t, 2);
  await page.addInitScript(() => {
    const base = {
      key: 'intent-fixture',
      quotedTotal: '413.00',
      body: {
        sesion_id: 1,
        compra: { productos: [{ producto_id: 1, cantidad: 1 }] },
        metodo: 'EFECTIVO',
        efectivo_recibido: '500.00',
      },
    };
    sessionStorage.setItem('dg.sale.v32.99.1', JSON.stringify(base));
    sessionStorage.setItem('dg.sale.v32.2.99', JSON.stringify(base));
    if (sessionStorage.getItem('test-invalid')) {
      base.body.efectivo_recibido = '1,2,3';
      sessionStorage.setItem('dg.sale.v32.2.1', JSON.stringify(base));
    }
  });
  await login(page);
  await page.waitForURL('**/empleado/pos');
  await visible(page.getByRole('heading', { name: 'Punto de venta', exact: true }));
  const recover = page.getByRole('button', { name: 'Recuperar cobro' });
  assert.equal(await recover.count(), 0);
  await page.evaluate(() => sessionStorage.setItem('test-invalid', 'true'));
  await page.reload();
  await login(page);
  await page.waitForURL('**/empleado/pos');
  await visible(page.getByText(/No se puede recuperar el registro del cobro/));
  assert.equal(await recover.count(), 0);
  assert.equal(calls.filter((call) => call.path === '/pos/checkout').length, 0);
});

test('Conciliación administrativa maneja indisponibilidad y presenta el evento confirmado por la API', async (t) => {
  let attempts = 0;
  const { page } = await setup(t, 1, ({ path }) => {
    if (path === '/pagos') return { json: { pagos: [], total: 0 } };
    if (path !== '/administracion/pagos/mercado-pago/eventos') return;
    if (++attempts === 1) return { status: 503, json: { detail: 'Proveedor no disponible' } };
    return { json: [{
      pago_id: 19, pago_externo: 'ORD19', version: '2026-12-05T10:00:00Z',
      estado: 'processed', resultado: 'APLICADO', moneda: 'MXN',
      monto: '413.00', reembolsado: '0.00', resolucion: null,
    }] };
  }, 390);
  await login(page);
  await page.waitForURL('**/admin/dashboard');
  await page.getByRole('button', { name: 'Abrir navegación administrativa' }).press('Enter');
  await page.getByRole('dialog').getByRole('link', { name: 'Pagos', exact: true }).click();
  await page.getByRole('button', { name: 'Conciliación de Mercado Pago' }).click();
  await visible(page.getByText('No se pudieron consultar los eventos de Mercado Pago.'));
  await page.getByRole('button', { name: 'Reintentar', exact: true }).click();
  await page.getByText(/ORD19/).click();
  await visible(page.getByText('Estado del proveedor'));
  assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
});

test('Conciliación distingue lista vacía, desconexión, falta de permisos y sesión expirada', async (t) => {
  const endpoint = '/administracion/pagos/mercado-pago/eventos';
  let mode = 'empty';
  const { page, calls } = await setup(t, 1, async ({ path, route }) => {
    if (path === '/pagos') return { json: { pagos: [], total: 0 } };
    if (path !== endpoint) return;
    if (mode === 'offline') {
      await route.abort('internetdisconnected');
      return true;
    }
    if (mode === 'forbidden') return { status: 403, json: { detail: 'Detalle interno de prueba' } };
    if (mode === 'expired') return { status: 401, json: { detail: 'Sesión vencida' } };
    return { json: [] };
  });
  await login(page);
  await page.waitForURL('**/admin/dashboard');
  await nav(page, 'Pagos');
  const toggle = page.getByRole('button', { name: 'Conciliación de Mercado Pago' });
  const panel = page.getByRole('region', { name: 'Eventos de Mercado Pago' });
  await toggle.click();
  await visible(panel.getByText('No hay eventos de Mercado Pago en esta página.'));
  mode = 'offline';
  await toggle.click();
  await toggle.click();
  await visible(panel.getByText('No se pudo conectar con el servidor para consultar los eventos.'));
  mode = 'forbidden';
  await panel.getByRole('button', { name: 'Reintentar' }).click();
  await visible(panel.getByText('Tu cuenta no tiene permiso para consultar estos eventos.'));
  assert.doesNotMatch(await panel.innerText(), /Detalle interno de prueba/);
  mode = 'expired';
  await panel.getByRole('button', { name: 'Reintentar' }).click();
  await page.waitForURL('**/login');
  assert.deepEqual(calls.filter((call) => call.path === endpoint).map((call) => call.method),
    ['GET', 'GET', 'GET', 'GET']);
});

test('Los cuatro temas persisten y se renderizan en administrador y empleado', async (t) => {
  const themes = [
    ['light', 'Claro'],
    ['dark', 'Oscuro'],
    ['cocoa', 'Café'],
    ['burgundy', 'Borgoña'],
  ];
  const expectedTokens = {
    light: ['#171717', '#fafafa'],
    dark: ['#fafafa', '#09090b'],
    cocoa: ['#79513a', '#f0e7dc'],
    burgundy: ['#6d0d1a', '#faf7f7'],
  };

  for (const [role, panel] of [
    [1, 'admin'],
    [2, 'employee'],
  ]) {
    for (const [theme, label] of themes) {
      const { page } = await setup(t, role);
      await login(page);
      await page.locator(role === 1 ? '.admin-shell' : '.employee-shell').waitFor();

      const picker = page.getByRole('button', { name: 'Cambiar tema visual' });
      await picker.click();
      const option = page.getByRole('menuitemradio', { name: new RegExp(label) });
      await option.click();
      await page.waitForFunction(
        (expected) => document.documentElement.dataset['theme'] === expected,
        theme,
      );

      assert.equal(await page.locator('html').getAttribute('data-theme'), theme);
      assert.deepEqual(
        [await themeToken(page, '--primary'), await themeToken(page, '--background')],
        expectedTokens[theme],
      );
      const officialLogo = page.locator(
        'img[src="/dulcegestion-identidad/dulcegestion-logo.svg"]',
      ).first();
      await officialLogo.waitFor();
      assert.equal(
        await officialLogo.evaluate((image) => image.complete && image.naturalWidth > 0),
        true,
      );
      if (themeEvidence) {
        await page.screenshot({
          path: resolve(themeEvidence, `${panel}-${theme}.png`),
          fullPage: true,
          animations: 'disabled',
        });
      }

      await page.reload();
      await page.waitForURL('**/login');
      assert.equal(await page.locator('html').getAttribute('data-theme'), theme);
      await login(page);
      await page.locator(role === 1 ? '.admin-shell' : '.employee-shell').waitFor();
      assert.equal(await page.locator('html').getAttribute('data-theme'), theme);
    }
  }
});
test('Registro administrativo de clientes envía los datos y actualiza la lista en tablet', async (t) => {
  let customer;
  const { page, calls } = await setup(t, 1, ({ path, req }) => {
    if (path !== '/clientes') return;
    if (req.method() === 'POST') {
      customer = { ...req.postDataJSON(), id: 81, activo: true };
      return { status: 201, json: customer };
    }
    return { json: { items: customer ? [customer] : [], total: customer ? 1 : 0 } };
  }, 820);
  await login(page);
  await page.getByRole('button', { name: 'Abrir navegación administrativa' }).press('Enter');
  await page.getByRole('dialog').getByRole('link', { name: 'Clientes', exact: true }).click();
  await page.getByRole('button', { name: 'Nuevo cliente' }).click();
  const dialog = page.getByRole('dialog', { name: 'Nuevo cliente' });
  await dialog.getByLabel('Nombre').fill('Cliente QA');
  await dialog.getByLabel('Correo electrónico').fill('cliente@example.org');
  await dialog.getByRole('button', { name: 'Crear cliente', exact: true }).click();
  await visible(page.getByRole('button', { name: 'Cliente QA', exact: true }));
  const posts = calls.filter((call) => call.method === 'POST' && call.path === '/clientes');
  assert.equal(posts.length, 1);
  assert.equal(JSON.parse(posts[0].body).email, 'cliente@example.org');
  assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
});

const invalidPersistedCash = [
  { label: 'insuficiente', received: '412.99' },
  { label: 'ambiguo', received: '1,2,3' },
  { label: 'cero', received: '0.00' },
  { label: 'negativo', received: '-500.00' },
  { label: 'ausente', received: undefined },
  { label: 'total inválido', received: '500.00', total: '1,2,3' },
  { label: 'total cero', received: '500.00', total: '0.00' },
];

for (const { label, received, total = '413.00' } of invalidPersistedCash) {
  test('POS conserva y bloquea el cobro persistido: ' + label, async (t) => {
    const { page, calls } = await setup(t, 2, ({ path }) =>
      path === '/pos/sesiones/activa' ? { json: { id: 1 } } : undefined,
    );
    const key = 'dg.sale.v32.2.1';
    const operation = {
      key: 'original-idempotency-key',
      quotedTotal: total,
      body: {
        sesion_id: 1,
        compra: { productos: [{ producto_id: 1, cantidad: 1 }] },
        metodo: 'EFECTIVO',
        efectivo_recibido: received,
      },
    };
    const raw = JSON.stringify(operation);
    await login(page);
    await page.waitForURL('**/empleado/pos');
    await page.evaluate(({ key, raw }) => sessionStorage.setItem(key, raw), { key, raw });
    await page.reload();
    await login(page);
    await page.waitForURL('**/empleado/pos');
    await visible(page.getByText(/No se puede recuperar el registro del cobro/));
    assert.equal(await page.getByRole('button', { name: 'Recuperar cobro' }).count(), 0);
    assert.equal(calls.filter((call) => call.path === '/pos/checkout').length, 0);
    assert.equal(await page.evaluate((key) => sessionStorage.getItem(key), key), raw);
  });
}

test('POS permite reenviar efectivo exacto únicamente en la sesión original', async (t) => {
  let activeShift = 2;
  const { page, calls } = await setup(t, 2, ({ path }) => {
    if (path === '/pos/sesiones/activa') return { json: { id: activeShift } };
    if (path === '/pos/checkout') return { status: 503, json: { detail: 'Resultado incierto' } };
  });
  const storageKey = 'dg.sale.v32.2.1';
  const operation = {
    key: 'original-idempotency-key',
    quotedTotal: '413.00',
    body: {
      sesion_id: 1,
      compra: { productos: [{ producto_id: 1, cantidad: 1 }] },
      metodo: 'EFECTIVO',
      efectivo_recibido: '413.00',
    },
  };
  const raw = JSON.stringify(operation);
  await page.addInitScript(({ storageKey, raw }) => sessionStorage.setItem(storageKey, raw), {
    storageKey,
    raw,
  });
  await login(page);
  await page.waitForURL('**/empleado/pos');
  const recover = page.getByRole('button', { name: 'Recuperar cobro' });
  await visible(recover);
  assert.ok(await recover.isDisabled());
  assert.equal(calls.filter((call) => call.path === '/pos/checkout').length, 0);

  activeShift = 1;
  await page.reload();
  await login(page);
  await recover.click();
  await visible(page.getByText('Consulta el estado antes de reintentar.', { exact: false }));
  const requests = calls.filter((call) => call.path === '/pos/checkout');
  assert.equal(requests.length, 1);
  assert.equal(requests[0].headers['idempotency-key'], operation.key);
  assert.deepEqual(JSON.parse(requests[0].body), operation.body);
  assert.equal(await page.evaluate((key) => sessionStorage.getItem(key), storageKey), raw);
});

test('OAuth MP local en cuatro temas, confirmación y desconexión', async (t) => {
  const root = '/administracion/mercado-pago';
  const state = 'X'.repeat(43);
  let connected = false;
  const { page, calls } = await setup(t, 1, ({ path, req }) => {
    if (!path.startsWith(root)) return;
    if (path === root + '/autorizar') {
      const url = new URL('https://auth.mercadopago.com/authorization');
      url.searchParams.set('state', state);
      url.searchParams.set('redirect_uri', server.url + '/mp-callback.html');
      return { json: { url: url.href } };
    }
    if (path === root + '/callback') {
      assert.deepEqual(req.postDataJSON(), { state, code: 'synthetic' });
      connected = true;
    }
    if (path === root + '/desconectar') {
      assert.deepEqual(req.postDataJSON(), { version: 3 });
      connected = false;
    }
    return { json: { conectado: connected, vendedor: connected ? '12345' : null,
      ambiente: 'test', configurado: true, version: connected ? 3 : 0 } };
  });
  await page.context().route('https://auth.mercadopago.com/**', (route) =>
    route.fulfill({ status: 302, headers: { location: server.url + '/mp-callback.html?state=' + state + '&code=synthetic' } }),
  );
  await login(page);
  await nav(page, 'Mercado Pago');
  await visible(page.getByText('Desconectado', { exact: true }));
  for (const [theme, label] of [['light','Claro'], ['dark','Oscuro'], ['cocoa','Café'], ['burgundy','Borgoña']]) {
    await page.getByRole('button', { name: 'Cambiar tema visual' }).click();
    await page.getByRole('menuitemradio', { name: new RegExp(label) }).click();
    await page.waitForFunction((name) => document.documentElement.dataset.theme === name, theme);
    await visible(page.getByText(/Ambiente de pruebas/));
    await visible(page.getByRole('button', { name: 'Conectar Mercado Pago', exact: true }));
  }
  await page.getByRole('button', { name: 'Conectar Mercado Pago', exact: true }).click();
  await visible(page.getByText(/ID 12345/));
  const disconnect = page.getByRole('button', { name: 'Desconectar Mercado Pago' });
  await disconnect.click();
  await page.getByRole('dialog').getByRole('button', { name: 'Cancelar' }).click();
  assert.equal(connected, true);
  await disconnect.click();
  await page.getByRole('dialog').getByRole('button', { name: 'Desconectar', exact: true }).click();
  await visible(page.getByText('Desconectado', { exact: true }));
  assert.equal(calls.filter((c) => c.path === root + '/callback').length, 1);
  assert.equal(calls.filter((c) => c.path === root + '/desconectar').length, 1);
});

test('OAuth MP denegación de acceso y reintento', async (t) => {
  const { page } = await setup(t, 1, ({ path }) => {
    if (path === '/administracion/mercado-pago')
      return { status: 403, json: { detail: 'Solo el propietario puede gestionar Mercado Pago' } };
  });
  await login(page);
  await nav(page, 'Mercado Pago');
  await visible(page.getByRole('button', { name: 'Reintentar' }));
  assert.equal(await page.getByRole('button', { name: 'Conectar Mercado Pago' }).count(), 0);
});

test('OAuth MP descarta la autorización cancelada por el vendedor', async (t) => {
  const root = '/administracion/mercado-pago';
  const state = 'Y'.repeat(43);
  const { page, calls } = await setup(t, 1, ({ path }) => {
    if (path === root + '/autorizar') {
      const url = new URL('https://auth.mercadopago.com/authorization');
      url.searchParams.set('state', state);
      url.searchParams.set('redirect_uri', server.url + '/mp-callback.html');
      return { json: { url: url.href } };
    }
    if (path.startsWith(root)) return { json: { configurado: true, conectado: false } };
  });
  await page.context().route('https://auth.mercadopago.com/**', (route) =>
    route.fulfill({ status: 302, headers: { location: server.url + '/mp-callback.html?state=' +
      state + '&error=access_denied&code=ignored' } }),
  );
  await login(page);
  await nav(page, 'Mercado Pago');
  await page.getByRole('button', { name: 'Conectar Mercado Pago', exact: true }).click();
  await visible(page.getByText(/Se canceló la autorización/));
  const callback = calls.find((c) => c.path === root + '/callback');
  assert.deepEqual(JSON.parse(callback.body), { state, code: null });
});

test('OAuth MP renueva acceso sin entregar tokens al navegador', async (t) => {
  const root = '/administracion/mercado-pago';
  let renewed = false;
  const { page, calls } = await setup(t, 1, ({ path }) => {
    if (!path.startsWith(root)) return;
    if (path === root + '/renovar') renewed = true;
    return { json: { configurado: true, conectado: renewed, vendedor: '12345',
      version: renewed ? 5 : 3, requiere_renovacion: !renewed } };
  });
  await login(page);
  await nav(page, 'Mercado Pago');
  await page.getByRole('button', { name: 'Renovar acceso' }).click();
  await visible(page.getByText('Conectado', { exact: true }));
  assert.deepEqual(JSON.parse(calls.find((c) => c.path === root + '/renovar').body), { version: 3 });
});

test('POS clientes, pausa con respuesta perdida, edición y cobro único', async (t) => {
  const base = '/pos/sesiones/1/carritos';
  const customer = { id: 10, nombre: 'Ana Pérez' };
  const item = { id: 1, nombre: 'Pastel', sku: 'TEST-1', precio: '30.00', cantidad: 8, categoria_id: 1 };
  let held;
  let lost = true;
  const { page, calls } = await setup(t, 2, ({ path, req }) => {
    if (path === '/pos/sesiones/activa') return { json: { id: 1 } };
    if (path === '/pos/categorias') return { json: [] };
    if (path === '/pagos/metodos') return { json: [{ id: 1, codigo: 'EFECTIVO', nombre: 'Efectivo' }] };
    if (path === '/pos/catalogo') return { json: [item] };
    if (path === '/pos/sesiones/1/clientes') return { json: [customer] };
    if (path === base && req.method() === 'GET') return { json: held ? [held] : [] };
    if (path === base || path === base + '/1/pausar') {
      held = { id: path === base ? 1 : 2, contenido: req.postDataJSON(), estado: 'EN_ESPERA' };
      if (lost) {
        lost = false;
        return { status: 503, json: { detail: 'Respuesta perdida' } };
      }
      return { status: 201, json: held };
    }
    if (path === base + '/' + held?.id)
      return { json: { ...held, cliente: customer, catalogo: [item] } };
    if (path === '/pos/checkout') return { status: 201, json: {
      id: 9, numero_ticket: 'T-9', cambio: '0.00', efectivo_recibido: '90.00',
      venta: { total: '90.00', detalles: [] }, pagos: [{ id: 2, metodo_pago_id: 1, estado: 'APROBADO' }],
      metodos: { 1: 'Efectivo' },
    } };
  });
  const button = (name) => page.getByRole('button', { name, exact: true });
  await login(page);
  await button('Agregar Pastel').click();
  await page.getByPlaceholder('Nombre, teléfono o correo').fill('Ana');
  await button('Seleccionar Ana Pérez #10').click();
  await button('Pausar venta').click();
  await visible(button('Recuperar guardado'));
  await page.reload();
  await login(page);
  await button('Recuperar guardado').click();
  await visible(button('Recuperar'));
  const pauses = calls.filter((c) => c.path === base && c.method === 'POST');
  assert.equal(pauses.length, 2);
  assert.ok(pauses[0].headers['idempotency-key']);
  assert.equal(pauses[0].headers['idempotency-key'], pauses[1].headers['idempotency-key']);
  assert.equal(pauses[0].body, pauses[1].body);
  assert.equal(held.contenido.cliente_id, 10);
  await button('Recuperar').click();
  await visible(button('Quitar cliente'));
  await page.locator('.stepper').getByRole('button', { name: 'Agregar Pastel' }).click();
  await button('Guardar y pausar').click();
  await button('Recuperar').click();
  await page.locator('.stepper').getByRole('button', { name: 'Agregar Pastel' }).click();
  await page.getByRole('button', { name: /^Cobrar/ }).click();
  await visible(page.getByText('Ana Pérez', { exact: true }));
  await page.getByRole('button', { name: /Importe exacto/ }).click();
  await page.getByRole('button', { name: /Confirmar cobro/ }).evaluate((el) => { el.click(); el.click(); });
  await visible(page.getByText('Ticket T-9'));
  const charges = calls.filter((c) => c.path === '/pos/checkout');
  assert.equal(charges.length, 1);
  assert.deepEqual(JSON.parse(charges[0].body), {
    sesion_id: 1, carrito_id: 2, total_esperado: '90.00', metodo: 'EFECTIVO',
    efectivo_recibido: '90.00', edicion: { cliente_id: 10, productos: [{ producto_id: 1, cantidad: 3 }] },
  });
});

test('Facturación móvil muestra al administrador los datos de la solicitud y sus acciones', async (t) => {
  const invoice = {
    id: 18, venta_id: 22, cliente_id: 10, tipo_persona: 'FISICA', rfc: 'XAXX010101000',
    razon_social: 'Receptor de prueba', regimen_fiscal: '616', codigo_postal_fiscal: '24000',
    direccion_fiscal: 'Calle de prueba 1', uso_cfdi: 'G03', email_fiscal: 'customer@example.com',
    estado: 'PENDIENTE', created_at: '2026-10-02T12:00:00Z',
  };
  const { page, calls } = await setup(t, 1, ({ path }) => {
    if (path === '/facturas') return { json: [invoice] };
    if (path === '/facturas/18') return { json: invoice };
    if (path === '/facturas/18/historial') return { json: [] };
  });
  await login(page);
  await nav(page, 'Facturas');
  await page.getByRole('button', { name: /Ver detalle de/ }).first().click();
  await visible(page.getByText(invoice.email_fiscal));
  await visible(page.getByText(invoice.direccion_fiscal));
  await visible(page.getByRole('button', { name: 'Cancelar solicitud' }));
  assert.equal(await page.getByRole('button', { name: 'Enviar aviso de factura' }).count(), 0);
  await page.getByRole('button', { name: 'Registrar emisión externa' }).click();
  await visible(page.getByText('UUID del documento externo', { exact: false }));
  assert.equal(calls.filter((c) => c.path.startsWith('/facturas') && c.method !== 'GET').length, 0);
});

test('Facturación móvil permite reintentar únicamente el aviso pendiente', async (t) => {
  const invoice = {
    id: 20, venta_id: 12, cliente_id: 10, estado: 'EMITIDA', aviso_enviado: false,
    razon_social: 'Receptor de prueba', email_fiscal: 'customer@example.com',
  };
  const { page, calls } = await setup(t, 1, ({ path }) => {
    if (path === '/facturas') return { json: [invoice] };
    if (path === '/facturas/20') return { json: invoice };
    if (path === '/facturas/20/historial') return { json: [] };
    if (path === '/facturas/20/notificar') {
      invoice.aviso_enviado = true;
      return { json: invoice };
    }
  });
  await login(page);
  await nav(page, 'Facturas');
  await page.getByRole('button', { name: /Ver detalle de/ }).first().click();
  await page.getByRole('button', { name: 'Enviar aviso de factura' }).click();
  await visible(page.getByText('Aviso de disponibilidad aceptado por Resend.'));
  assert.equal(calls.filter((c) => c.path === '/facturas/20/notificar').length, 1);
  assert.equal(calls.filter((c) => c.method === 'PATCH').length, 0);
});

test('Reportes comerciales · mes de Mérida, totales y rankings por sucursal', async (t) => {
  const queries = [];
  const { page } = await setup(t, 1, ({ path, req }) => {
    const q = new URL(req.url()).searchParams;
    if (path === '/reportes/ventas') {
      queries.push(q);
      if (q.get('agrupacion') === 'sucursal')
        return { json: [{ grupo: '2', total: '0.00', ventas: 0, total_periodo: '100.11' }] };
      return { json: [{ grupo: '2024-02-05 00:00:00', ventas: 1, total: '30.11', total_periodo: '100.11' }] };
    }
    if (path === '/reportes/productos') {
      queries.push(q);
      return { json: [{ producto_id: q.get('menos_vendidos') === 'true' ? 8 : 7, cantidad: 2, total: '50.00', total_periodo: '90.10' }] };
    }
    if (path === '/productos') return { json: { productos: [{ id: 7, nombre: 'Pastel' }, { id: 8, nombre: 'Tarta' }] } };
  });
  await page.route('**/config.json', (route) => route.fulfill({
    json: { apiBaseUrl: '/api', reportTimeZone: 'America/Merida' },
  }));
  await login(page);
  await nav(page, 'Reportes');
  const apply = page.getByRole('button', { name: 'Aplicar filtros' });
  await page.locator('[name=month]').fill('2024-02');
  await page.locator('[name=group]').selectOption('semana');
  await apply.click();
  await visible(page.getByText('Semana del 2024-02-05'));
  await visible(page.getByText(/Ingreso neto del periodo.*100.11/));
  const q = queries.at(-1);
  assert.equal(q.get('agrupacion'), 'semana');
  assert.equal(q.get('desde'), '2024-02-01T06:00:00.000Z');
  assert.equal(q.get('hasta'), '2024-03-01T06:00:00.000Z');
  await page.locator('[name=group]').selectOption('sucursal');
  await page.locator('[name=order]').selectOption('total_asc');
  await apply.click();
  await visible(page.locator('.report-visual').getByText('Norte'));
  assert.equal(queries.at(-1).get('orden'), 'total_asc');
  await page.locator('.report-tabs').getByText('Productos').click();
  await visible(page.getByText(/Productos del periodo.*90.10/));
  await page.locator('[name=branch]').selectOption('2');
  await page.locator('[name=least]').check();
  await apply.click();
  await visible(page.locator('dg-bar-chart').getByText('Tarta'));
  await visible(page.locator('dg-data-table').getByText('Tarta'));
  assert.equal(queries.at(-1).get('menos_vendidos'), 'true');
  assert.equal(queries.at(-1).get('sucursal_id'), '2');
  assert.equal(queries.at(-1).get('hasta'), '2024-03-01T06:00:00.000Z');
});

test('Reportes comerciales · dashboard usa el neto del periodo por canal', async (t) => {
  const { page } = await setup(t, 1, ({ path }) => {
    if (path === '/ventas') return { json: { ventas: [
      { id: 1, tipo: 'FISICA', total: '999.00', estado: 'PENDIENTE' },
    ] } };
    if (path === '/reportes/canales') return { json: { DOMICILIO: { neto: '31.03' } } };
  });
  await login(page);
  const chart = page.locator('dg-donut-chart').filter({ hasText: 'DOMICILIO' });
  await visible(chart);
  assert.match(await chart.innerText(), /31\.03/);
  assert.doesNotMatch(await chart.innerText(), /999/);
});

test('Registrar empleado valida, conserva datos y espera la confirmación antes de mostrar el código', async (t) => {
  const attempts = [];
  const code = Array(8).fill('ABCD').join('-');
  const pending = Promise.withResolvers();
  const { page } = await setup(t, 1, async ({ path, req }) => {
    if (path !== '/empleados' || req.method() !== 'POST') return;
    attempts.push(req.postDataJSON());
    if (attempts.length === 1)
      return { status: 409, json: { detail: 'El nombre de usuario ya está en uso' } };
    if (attempts.length === 2)
      return {
        status: 422,
        json: {
          detail: [
            { loc: ['body', 'email'], msg: 'Correo ya registrado' },
            { loc: ['body', 'telefono'], msg: 'Teléfono duplicado' },
          ],
        },
      };
    if (attempts.length === 3)
      return { status: 400, json: { detail: 'InternalError: { "trace": 123 }' } };
    await pending.promise;
    return { json: { ...person, activacion: { codigo: code, expira_en: '2030-01-01T00:00:00Z' } } };
  });
  await login(page);
  await nav(page, 'Empleados');
  const open = page.getByRole('button', { name: 'Registrar empleado' });
  await open.click();
  const dialog = page.getByRole('dialog', { name: 'Registrar empleado' });
  const submit = dialog.locator('[type=submit]');
  const field = (name) => dialog.locator('#account-' + name);
  await visible(dialog);
  assert.equal(await dialog.locator('[aria-invalid=true]').count(), 0);
  await submit.click();
  await visible(dialog.locator('#account-nombre:focus'));
  assert.equal(await dialog.locator('[aria-invalid=true]').count(), 5);
  assert.equal(attempts.length, 0);
  await field('nombre').fill('Ana');
  await field('apellido').fill('López');
  await field('puesto').fill('Caja');
  await field('sucursal_id').selectOption({ label: 'Centro' });
  for (const [name, value] of [
    ['username', 'a!'],
    ['username', 'ana@'],
    ['username', 'a'.repeat(51)],
    ['email', 'ana@'],
    ['telefono', '1234'],
  ]) {
    await field(name).fill(value);
    await visible(dialog.locator('dg-field[data-state=invalid] #account-' + name));
  }
  await field('username').fill('ana.local');
  await visible(dialog.getByText('Formato correcto'));
  await field('email').clear();
  await field('telefono').clear();
  await submit.click();
  await visible(dialog.getByText(/usuario ya está en uso/));
  assert.deepEqual(attempts[0], {
    nombre: 'Ana',
    apellido: 'López',
    puesto: 'Caja',
    sucursal_id: 1,
    username: 'ana.local',
    email: null,
    telefono: null,
    permisos: [],
  });
  assert.equal(await field('nombre').inputValue(), 'Ana');
  await field('username').fill('ana.local2');
  await field('email').fill('ana@example.org');
  await field('telefono').fill('1234567890');
  for (const name of ['Vender', 'Operar caja', 'Gestionar pedidos', 'Repartir'])
    await dialog.getByRole('checkbox', { name }).check();
  await dialog.getByRole('checkbox', { name: 'Repartir' }).press('Space');
  await visible(dialog.getByText('3 de 4'));
  await submit.click();
  await visible(dialog.getByText(/correo electrónico ya está registrado/));
  await visible(dialog.getByText(/teléfono ya está registrado/));
  assert.deepEqual(attempts[1].permisos, ['vender', 'operar_caja', 'gestionar_pedidos']);
  await field('email').clear();
  await field('telefono').clear();
  await submit.click();
  await visible(dialog.getByRole('alert'));
  assert.doesNotMatch(await dialog.innerText(), /InternalError|trace/);
  await submit.click();
  await visible(dialog.getByText('Registrando…'));
  assert.ok(await submit.isDisabled());
  await page.keyboard.press('Escape');
  assert.ok(await dialog.isVisible());
  assert.equal(await page.locator('dialog code,.registered').count(), 0);
  pending.resolve();
  await visible(page.locator('dialog .registered'));
  assert.equal(attempts.length, 4);
  assert.equal(await page.locator('dialog code').innerText(), code);
  await page.evaluate(() => {
    Object.defineProperty(navigator, 'clipboard', {
      value: {
        writeText: async (value) => {
          window.copied = value;
        },
      },
    });
  });
  await page.getByRole('button', { name: 'Copiar código' }).click();
  await visible(page.getByText('Código copiado.'));
  assert.equal(await page.evaluate(() => window.copied), code);
});

test('Registrar empleado en móvil mantiene las acciones visibles y restaura el foco', async (t) => {
  const { page } = await setup(t, 1, undefined, 320);
  await login(page);
  await page.getByRole('button', { name: 'Abrir navegación administrativa' }).click();
  await page.getByRole('dialog').getByRole('link', { name: 'Empleados', exact: true }).click();
  const open = page.getByRole('button', { name: 'Registrar empleado' });
  await open.click();
  const dialog = page.locator('dialog.dg-modal');
  await visible(dialog);
  await axe(page);
  await dialog.locator('#account-sucursal_id').waitFor();
  const footer = dialog.locator('footer');
  const before = await footer.boundingBox();
  await dialog.getByRole('checkbox', { name: 'Repartir' }).check();
  assert.deepEqual(await footer.boundingBox(), before);
  assert.ok(await dialog.evaluate((e) => e.scrollWidth <= e.clientWidth));
  await page.keyboard.press('Escape');
  await dialog.waitFor({ state: 'hidden' });
  assert.ok(await open.evaluate((e) => e === document.activeElement));
  await open.click();
  await visible(dialog.getByText('0 de 4'));
  await dialog.getByRole('button', { name: 'Cancelar' }).click();
  await dialog.waitFor({ state: 'hidden' });
});
