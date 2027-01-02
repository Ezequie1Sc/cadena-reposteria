import { describe, test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';
import { frontendServer } from './server.mjs';
import { createPos, openPos, session } from './pos-fixture.mjs';

let browser, server;
before(async () => {
  server = await frontendServer();
  browser = await chromium.launch(
    process.env.CHROME_PATH ? { executablePath: process.env.CHROME_PATH } : { channel: 'chrome' },
  );
});
after(async () => {
  await browser?.close();
  await server?.close();
});

async function start(t, options = {}) {
  const context = await browser.newContext({
    viewport: { width: options.width ?? 1280, height: 900 },
    reducedMotion: 'reduce',
  });
  const page = await context.newPage();
  page.setDefaultTimeout(8000);
  const errors = [];
  page.on('pageerror', (error) => errors.push(error.message));
  t.after(async () => {
    await context.close();
    assert.deepEqual(errors, []);
  });
  return { page, ...(await openPos(page, server.url, options)) };
}
const press = (scope, name) => scope.getByRole('button', { name, exact: true }).first().click();
const see = (scope, value) => scope.getByText(value).first().waitFor();
const confirmation = (page) => page.locator('app-confirm-dialog dialog[open]');
const task = (page) => page.locator('dg-modal dialog');
const posts = (calls, path) => calls.filter((c) => c.method === 'POST' && c.path === path);
const cake = 'Agregar Pastel de tres leches con fresas';
// La navegación lateral se recoge en el siguiente cuadro tras cambiar el ancho.
const fits = (page) =>
  page
    .waitForFunction(() => document.documentElement.scrollWidth <= window.innerWidth, null, {
      timeout: 1500,
    })
    .then(() => true)
    .catch(() => false);
async function pay(page) {
  await press(page, cake);
  await page.getByRole('button', { name: /^Cobrar/ }).click();
}
async function axe(page) {
  if (!(await page.evaluate(() => 'axe' in window)))
    await page.addScriptTag({ path: 'node_modules/axe-core/axe.min.js' });
  return page.evaluate(async () =>
    (
      await window.axe.run(document, { runOnly: ['wcag2a', 'wcag2aa', 'wcag21aa'] })
    ).violations.flatMap((v) => v.nodes.map((n) => [v.id, n.target, n.failureSummary])),
  );
}

describe('Punto de venta, caja y reportes', { concurrency: 4 }, () => {
  test('Catálogo: búsqueda, categorías, vacío y error con reintento', async (t) => {
    let down = false;
    const { page, calls } = await start(t, {
      api: ({ path }) =>
        down && path === '/pos/catalogo' ? { status: 503, json: { detail: 'Sin servicio' } } : null,
    });
    await page.locator('.pos-tile').first().waitFor();
    await press(page, 'Pan dulce');
    await page.waitForFunction(
      () => !document.querySelector('[aria-label="Agregar Galleta de avena"]'),
    );
    const last = () => calls.filter((c) => c.path === '/pos/catalogo').at(-1).query;
    assert.equal(last().get('categoria_id'), '2');
    await page.getByLabel('Buscar productos').fill('zzz');
    await see(page, 'No encontramos productos');
    await press(page, 'Limpiar filtros');
    await page.locator('.pos-tile').first().waitFor();
    down = true;
    await press(page, 'Galletas');
    await see(page, /No se pudo cargar el catálogo/);
    down = false;
    await press(page, 'Reintentar');
    await page.locator('.pos-tile').first().waitFor();
  });

  test('Carrito: cantidades, límite de existencias y total', async (t) => {
    const { page } = await start(t);
    const cart = page.locator('.pos-cart');
    const add = cart.getByRole('button', { name: 'Agregar Galleta de avena' });
    await press(page, 'Agregar Galleta de avena');
    await add.click();
    await add.click();
    await see(cart, 'Alcanzaste las existencias disponibles.');
    assert.ok(await add.isDisabled());
    await see(cart, 'Cobrar · $72.00');
    await press(cart, 'Quitar Galleta de avena');
    await see(cart, 'Cobrar · $48.00');
    await press(cart, 'Eliminar Galleta de avena');
    await see(cart, 'Tu venta está vacía');
    assert.ok(await page.getByRole('button', { name: /^Cobrar/ }).isDisabled());
  });

  test('Efectivo: orientación, cambio, un solo cobro y ticket', async (t) => {
    const { page, calls } = await start(t);
    await pay(page);
    const confirm = page.getByRole('button', { name: /^Confirmar cobro/ });
    await see(page, 'Falta efectivo por $385.00.');
    await press(page, '+$200');
    await see(page, 'Falta efectivo por $185.00.');
    assert.ok(await confirm.isDisabled());
    await press(page, 'Deshacer');
    await press(page, '+$500');
    await see(page.locator('.pos-change'), '$115.00');
    await confirm.evaluate((button) => {
      button.click();
      button.click();
    });
    await see(page, '¡Pago confirmado!');
    const sent = posts(calls, '/pos/checkout');
    assert.equal(sent.length, 1);
    assert.match(sent[0].headers['idempotency-key'], /^[\da-f-]{36}$/);
    assert.deepEqual(sent[0].body, {
      sesion_id: 4,
      compra: { productos: [{ producto_id: 1, cantidad: 1 }] },
      metodo: 'EFECTIVO',
      efectivo_recibido: '500.00',
    });
    await press(page, 'Nueva venta');
    await see(page, 'Tu venta está vacía');
  });

  test('Tarjeta y transferencia: referencia y verificación obligatorias', async (t) => {
    const { page, calls } = await start(t);
    await pay(page);
    await press(page, 'Tarjeta');
    const reference = page.locator('#reference');
    const confirm = page.getByRole('button', { name: /^Confirmar cobro/ });
    await reference.fill('A');
    await reference.blur();
    await see(page, 'La referencia debe tener al menos 3 caracteres.');
    assert.equal(await reference.getAttribute('aria-invalid'), 'true');
    await reference.fill('  AUT-22 ');
    await see(page, 'Confirma que recibiste el pago.');
    assert.ok(await confirm.isDisabled());
    await press(page, 'Transferencia');
    assert.equal(await reference.inputValue(), '');
    await reference.fill('SPEI-1');
    await page.getByLabel('Confirmo que recibí correctamente el pago.').check();
    await confirm.click();
    await see(page, '¡Pago confirmado!');
    const { metodo, referencia, verificado } = posts(calls, '/pos/checkout')[0].body;
    assert.deepEqual([metodo, referencia, verificado], ['SPEI', 'SPEI-1', true]);
  });

  test('Pago rechazado: sin segundo cobro y regreso a la venta', async (t) => {
    const { page, calls } = await start(t);
    await pay(page);
    await press(page, 'Tarjeta');
    await page.locator('#reference').fill('RECHAZAR');
    await page.getByLabel('Confirmo que recibí correctamente el pago.').check();
    await page.getByRole('button', { name: /^Confirmar cobro/ }).click();
    const alert = page.getByRole('alert').filter({ hasText: 'Pago rechazado' });
    await see(alert, /La terminal rechazó la operación/);
    await press(page, 'Volver al cobro');
    await see(page, 'Tu venta está vacía');
    assert.equal(posts(calls, '/pos/checkout').length, 1);
  });

  test('Cobro incierto: recupera con la misma clave y avisa si el turno es otro', async (t) => {
    let fail = true;
    const { page, calls, login } = await start(t, {
      api: ({ path }) =>
        fail && path === '/pos/checkout' ? { status: 503, json: { detail: 'Incierto' } } : null,
    });
    await pay(page);
    await page.getByRole('button', { name: /^Importe exacto/ }).click();
    await page.getByRole('button', { name: /^Confirmar cobro/ }).click();
    await see(page, 'Cobro pendiente de confirmación');
    await login();
    fail = false;
    await press(page, 'Recuperar cobro');
    await see(page, '¡Pago confirmado!');
    const sent = posts(calls, '/pos/checkout');
    assert.equal(sent.length, 2);
    assert.equal(sent[0].headers['idempotency-key'], sent[1].headers['idempotency-key']);
    assert.deepEqual(sent[0].body, sent[1].body);
    await page.evaluate(() =>
      sessionStorage.setItem(
        'dg.sale.v32.2.1',
        JSON.stringify({
          key: 'otra',
          quotedTotal: '10.00',
          body: {
            sesion_id: 99,
            compra: { productos: [{ producto_id: 1, cantidad: 1 }] },
            metodo: 'EFECTIVO',
            efectivo_recibido: '10.00',
          },
        }),
      ),
    );
    await login();
    await see(page, /pertenece al turno #99/);
  });

  test('Ventas pausadas: guardar, recuperar y descartar con confirmación', async (t) => {
    const { page, calls } = await start(t);
    await press(page, cake);
    await page.getByPlaceholder('Nombre, teléfono o correo').fill('ana');
    await press(page, 'Seleccionar Ana Pérez #10');
    await press(page, 'Pausar venta');
    await see(page, 'Venta pausada correctamente. Puedes atender a otro cliente.');
    await press(page, 'Descartar');
    await confirmation(page).getByRole('button', { name: 'Cancelar' }).click();
    assert.equal(calls.filter((c) => c.method === 'DELETE').length, 0);
    await press(page, 'Recuperar');
    await see(page, 'Ana Pérez');
    await press(page, 'Volver sin guardar');
    await press(page, 'Ver pausadas');
    await press(page, 'Descartar');
    await press(confirmation(page), 'Descartar venta');
    await see(page, 'No hay ventas pausadas.');
    assert.equal(calls.filter((c) => c.method === 'DELETE').length, 1);
  });

  test('Apertura de turno: validación, confirmación y mismos datos', async (t) => {
    const { page, calls } = await start(t, { section: 'cash', pos: createPos(undefined, { open: false }) });
    await see(page, 'Abre tu caja');
    await press(page, 'Abrir turno');
    await see(page, 'Escribe el importe. Usa 0.00 si no hay efectivo.');
    await page.getByLabel('Fondo inicial').fill('12,5');
    await press(page, 'Abrir turno');
    await see(page, /Usa solo números y punto decimal/);
    assert.equal(posts(calls, '/pos/sesiones').length, 0);
    await press(page, '$500');
    await press(page, 'Abrir turno');
    await see(confirmation(page), /Fondo inicial: \$500\.00/);
    await press(confirmation(page), 'Abrir turno');
    await see(page, 'Turno abierto correctamente.');
    assert.deepEqual(posts(calls, '/pos/sesiones')[0].body, { caja_id: 1, fondo: '500.00' });
  });

  test('Movimiento: conserva la clave tras una respuesta perdida', async (t) => {
    let fail = true;
    const { page, calls } = await start(t, {
      section: 'cash',
      api: ({ path, method }) =>
        fail && method === 'POST' && path.endsWith('/movimientos') ? 'abort' : null,
    });
    const income = page.getByRole('button', { name: /^Ingresar efectivo/ });
    await income.click();
    await press(task(page), 'Registrar movimiento');
    await see(task(page), 'Escribe el importe del movimiento.');
    await task(page).getByLabel('Importe del movimiento').fill('0.00');
    await task(page).getByLabel('Motivo del movimiento').fill(' ab ');
    await see(task(page), /Usa un importe mayor que cero/);
    await see(task(page), 'Describe el motivo con al menos 3 caracteres.');
    await task(page).getByLabel('Importe del movimiento').fill('250.50');
    await task(page).getByLabel('Motivo del movimiento').fill('Cambio de monedas');
    await press(task(page), 'Registrar movimiento');
    await see(confirmation(page), /Ingreso de efectivo: \$250\.50/);
    await press(confirmation(page), 'Confirmar movimiento');
    await confirmation(page).getByRole('alert').waitFor();
    fail = false;
    await press(confirmation(page), 'Cancelar');
    await press(task(page), 'Recuperar resultado');
    await press(confirmation(page), 'Confirmar movimiento');
    await see(page, 'Movimiento registrado correctamente.');
    const sent = calls.filter((c) => c.method === 'POST' && c.path.endsWith('/movimientos'));
    assert.equal(sent.length, 2);
    assert.equal(sent[0].headers['idempotency-key'], sent[1].headers['idempotency-key']);
    assert.deepEqual(sent[1].body, {
      tipo: 'INGRESO',
      importe: '250.50',
      motivo: 'Cambio de monedas',
    });
    await page.waitForFunction(() => document.activeElement?.textContent.includes('Ingresar'));
  });

  test('Corte: diferencia en vivo, confirmación y comprobante', async (t) => {
    const { page, calls } = await start(t, { section: 'cash' });
    await page.getByRole('button', { name: /^Cerrar turno/ }).click();
    await task(page).getByLabel('Efectivo contado').fill('1066.50');
    await see(task(page), 'Caja cuadrada');
    await task(page).getByLabel('Efectivo contado').fill('1000');
    await see(task(page), 'Faltante de efectivo');
    await press(task(page), 'Confirmar cierre');
    await see(confirmation(page), /Faltante de efectivo: -\$66\.50/);
    await press(confirmation(page), 'Cerrar turno');
    await see(page, 'Turno cerrado correctamente');
    assert.deepEqual(posts(calls, '/pos/sesiones/4/cerrar')[0].body, { contado: '1000' });
  });

  test('Administración: registra cajas, retira efectivo y consulta cortes', async (t) => {
    const { page, calls } = await start(t, { role: 1, section: 'cash' });
    await press(page, 'Registrar caja');
    await see(page, 'Selecciona una sucursal.');
    await page.locator('[name=branch]').selectOption({ index: 1 });
    await page.getByLabel('Nombre de caja').fill(' Caja terraza ');
    await press(page, 'Registrar caja');
    await press(confirmation(page), 'Registrar caja');
    await see(page, 'Caja registrada correctamente.');
    assert.deepEqual(posts(calls, '/pos/cajas')[0].body, { sucursal_id: 1, nombre: 'Caja terraza' });
    await see(page, /Faltante -\$50\.00/);
    await press(page, 'Ver turno #4');
    await page.getByRole('button', { name: /^Retirar efectivo/ }).click();
    await task(page).getByLabel('Importe del movimiento').fill('99999');
    await task(page).getByLabel('Motivo del movimiento').fill('Depósito bancario');
    await press(task(page), 'Registrar movimiento');
    await press(confirmation(page), 'Confirmar movimiento');
    await see(confirmation(page), 'Efectivo insuficiente en caja');
  });

  test('Caja: esqueleto, error y reintento', async (t) => {
    let down = true;
    const { page } = await start(t, {
      section: 'cash',
      api: ({ path }) =>
        down && path === '/pos/cajas' ? { status: 503, json: { detail: 'Sin servicio' } } : null,
    });
    await page.locator('.dg-stalled [role=alert]').waitFor();
    down = false;
    await press(page, 'Reintentar');
    await see(page, 'Efectivo esperado en caja');
  });

  test('Reportes: periodo rápido, fechas, error, páginas y CSV original', async (t) => {
    let down = false;
    const { page, calls } = await start(t, {
      role: 1,
      section: 'reports',
      api: ({ path }) =>
        down && path.startsWith('/reportes/pagos')
          ? { status: 503, json: { detail: 'Sin servicio' } }
          : null,
    });
    await page.locator('dg-data-table').waitFor();
    // El número de página cambia antes de que salga la consulta.
    await Promise.all([
      page.waitForResponse((r) => r.url().includes('/reportes/ventas')),
      press(page, 'Siguiente →'),
    ]);
    await see(page, 'Página 2');
    const last = () => calls.filter((c) => c.path === '/reportes/ventas').at(-1).query;
    assert.equal(last().get('offset'), '25');
    await page.locator('[name=from]').fill('2026-11-20');
    await page.locator('[name=to]').fill('2026-11-10');
    await press(page, 'Aplicar filtros');
    await see(page, 'La fecha final debe ser igual o posterior a la inicial.');
    await press(page, '7 días');
    await press(page, 'Aplicar filtros');
    await page.waitForFunction(() => document.querySelectorAll('tbody tr').length === 7);
    assert.equal(Date.parse(last().get('hasta')) - Date.parse(last().get('desde')), 7 * 86400000);
    down = true;
    await press(page, 'Pagos');
    await page.locator('.dg-stalled').waitFor();
    down = false;
    await press(page, 'Reintentar');
    await see(page.locator('dg-data-table'), 'Aprobado');
    const [file] = await Promise.all([
      page.waitForEvent('download'),
      press(page, 'Exportar página CSV'),
    ]);
    const chunks = [];
    for await (const chunk of await file.createReadStream()) chunks.push(chunk);
    assert.match(Buffer.concat(chunks).toString(), /"EFECTIVO","APROBADO"/);
  });

  test('Resumen: error con reintento y filtro por sucursal', async (t) => {
    let down = true;
    const { page, calls } = await start(t, {
      role: 1,
      section: 'dashboard',
      api: ({ path }) =>
        down && path === '/reportes/dashboard'
          ? { status: 503, json: { detail: 'Sin servicio' } }
          : null,
    });
    await see(page, /Indicadores no disponibles/);
    down = false;
    await press(page, 'Reintentar');
    await page.locator('.kpi-grid').waitFor();
    await page.getByLabel('Sucursal', { exact: true }).selectOption('2');
    await page.waitForFunction(() => document.querySelector('.kpi-grid'));
    const last = calls.filter((c) => c.path === '/reportes/dashboard').at(-1);
    assert.equal(last.query.get('sucursal_id'), '2');
  });

  test('Confirma tu identidad: error, mostrar contraseña, teclado y cierre', async (t) => {
    let tries = 0;
    const { page } = await start(t, {
      role: 1,
      section: 'administrators',
      api: ({ path, method, body }) => {
        if (path === '/administradores' && method === 'POST')
          return { status: 403, json: { detail: 'Vuelve a iniciar sesión para confirmar la operación' } };
        if (path === '/auth/login' && ++tries > 1)
          return body.password === 'correcta'
            ? { json: session(1) }
            : { status: 401, json: { detail: 'Credenciales inválidas' } };
      },
    });
    const form = page.getByRole('dialog', { name: 'Registrar administrador' });
    const open = async () => {
      await press(form, 'Registrar administrador');
      await challenge.waitFor();
    };
    const challenge = page.getByRole('dialog', { name: 'Confirma tu identidad' });
    await press(page, 'Registrar administrador');
    await form.getByLabel('Nombre', { exact: true }).fill('María');
    await form.getByLabel('Apellido').fill('García');
    await form.getByLabel('Nombre de usuario').fill('maria.local');
    await open();
    const input = challenge.getByLabel('Contraseña de tu cuenta');
    assert.ok(await input.evaluate((e) => e === document.activeElement));
    assert.deepEqual(await axe(page), []);
    await press(challenge, 'Mostrar');
    await challenge.locator('input[type=text]').waitFor();
    await input.fill('incorrecta');
    await press(challenge, 'Confirmar identidad');
    await challenge.locator('input[aria-invalid=true]').waitFor();
    assert.ok((await challenge.getByRole('alert').innerText()).trim());
    assert.equal(await input.inputValue(), '');
    await page.keyboard.press('Escape');
    await challenge.waitFor({ state: 'hidden' });
    await open();
    assert.equal(await input.getAttribute('type'), 'password');
    await input.fill('correcta');
    await input.press('Enter');
    await challenge.waitFor({ state: 'hidden' });
    assert.equal(tries, 3);
  });

  const widths = [320, 390, 768, 1024, 1440];
  for (const theme of ['light', 'dark', 'cocoa', 'burgundy']) {
    test(`Tema ${theme}: venta, cobro y caja accesibles de 320 a 1440 px`, async (t) => {
      const { page, go } = await start(t, { theme });
      const check = async (name) => {
        for (const width of widths) {
          await page.setViewportSize({ width, height: 900 });
          assert.ok(await fits(page), `${name} desborda en ${width}`);
        }
        for (const width of [320, 1440]) {
          await page.setViewportSize({ width, height: 900 });
          assert.deepEqual(await axe(page), [], name + ' ' + width);
        }
      };
      await press(page, cake);
      await press(page, 'Agregar Galleta de avena');
      await check('Venta');
      const small = await page
        .locator('.register button:visible')
        .evaluateAll((all) =>
          all.filter((b) => b.getBoundingClientRect().height < 44).map((b) => b.textContent.trim()),
        );
      assert.deepEqual(small, [], 'controles táctiles de al menos 44 px');
      await page.setViewportSize({ width: 390, height: 900 });
      await press(page, 'Ver venta actual $409.00');
      await page.getByRole('button', { name: /^Cobrar/ }).click();
      await press(page, '+$500');
      await check('Efectivo');
      await press(page, 'Tarjeta');
      await page.locator('#reference').fill('A');
      await page.locator('#reference').blur();
      await check('Tarjeta');
      await press(page, 'Efectivo');
      await page.getByRole('button', { name: /^Confirmar cobro/ }).click();
      await see(page, '¡Pago confirmado!');
      await check('Ticket');
      await go('cash');
      await page.locator('.cash-operations').waitFor();
      await check('Caja');
      await page.getByRole('button', { name: /^Cerrar turno/ }).click();
      await task(page).getByLabel('Efectivo contado').fill('900');
      await check('Corte');
    });
    test(`Tema ${theme}: resumen, reportes y cajas accesibles de 320 a 1440 px`, async (t) => {
      const { page, go } = await start(t, { theme, role: 1, section: 'dashboard' });
      for (const [name, ready] of [
        ['dashboard', '.recent-card .list-table'],
        ['reports', 'dg-data-table'],
        ['cash', '.list-table'],
      ]) {
        if (name !== 'dashboard') await go(name);
        await page.locator(ready).waitFor();
        for (const width of widths) {
          await page.setViewportSize({ width, height: 900 });
          assert.ok(await fits(page), `${name} desborda en ${width}`);
        }
        for (const width of [320, 1440]) {
          await page.setViewportSize({ width, height: 900 });
          assert.deepEqual(await axe(page), [], name + ' ' + width);
        }
      }
    });
  }
});
