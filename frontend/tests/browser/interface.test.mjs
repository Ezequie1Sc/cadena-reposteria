import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';
import { createRequire } from 'node:module';
import { frontendServer } from './server.mjs';
const require = createRequire(import.meta.url);
let browser, server;
before(async () => {
  server = await frontendServer();
  browser = await chromium.launch({
    executablePath: process.env.CHROME_PATH || undefined,
    args: ['--no-sandbox', '--disable-dev-shm-usage'],
  });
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
      product.imagen_url = '/brand.svg';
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
  const png = Buffer.from(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/w8AAgMBgLmFuXcAAAAASUVORK5CYII=',
    'base64',
  );
  await file.setInputFiles({ name: 'concha.png', mimeType: 'image/png', buffer: png });
  await visible(page.getByAltText('Vista previa de la fotografía'));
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
  const account = page.getByRole('dialog', { name: 'Registrar cuenta' });
  await account.getByLabel('Nombre', { exact: true }).fill('María');
  await account.getByLabel('Apellido').fill('García');
  await account.getByLabel('Nombre de usuario').fill('maria.local');
  await account.getByRole('button', { name: 'Guardar cuenta' }).click();
  const challenge = page.getByRole('dialog', { name: 'Confirma tu identidad' });
  await challenge.getByLabel('Contraseña de tu cuenta').fill('password-de-prueba');
  await challenge.getByRole('button', { name: 'Confirmar identidad' }).click();
  await challenge.waitFor({ state: 'hidden' });
  assert.equal(attempts, 1);
  await account.getByRole('button', { name: 'Guardar cuenta' }).click();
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
  await visible(page.getByRole('button', { name: /PED-12.*EN_CAMINO/ }));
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

test('Los temas Claro, Oscuro y Café persisten después de recargar', async (t) => {
  const { page } = await setup(t);
  await login(page);
  const picker = page.getByRole('button', { name: 'Cambiar tema visual' });
  await picker.waitFor();
  for (const [theme, label] of [['dark', 'Oscuro'], ['cocoa', 'Café'], ['light', 'Claro']]) {
    await picker.focus();
    await picker.press('ArrowDown');
    const option = page.getByRole('menuitemradio', { name: new RegExp(label) });
    await option.focus();
    await option.press('Enter');
    assert.equal(await page.locator('html').getAttribute('data-theme'), theme);
    await page.reload();
    await page.waitForURL('**/login');
    await login(page);
    await picker.waitFor();
    assert.equal(await page.locator('html').getAttribute('data-theme'), theme);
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
  await dialog.getByRole('button', { name: 'Guardar', exact: true }).click();
  await visible(page.getByRole('button', { name: 'Cliente QA', exact: true }));
  const posts = calls.filter((call) => call.method === 'POST' && call.path === '/clientes');
  assert.equal(posts.length, 1);
  assert.equal(JSON.parse(posts[0].body).email, 'cliente@example.org');
  assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
});
