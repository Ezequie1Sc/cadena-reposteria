import { mkdir } from 'node:fs/promises';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import { setTimeout as wait } from 'node:timers/promises';
import { chromium } from 'playwright-core';
import { frontendServer } from './server.mjs';
import { createServer } from 'node:net';

test('Angular + FastAPI real: sesión, catálogo, empleados y denegación por rol', async (t) => {
  const free = createServer();
  await new Promise((ok) => free.listen(0, '127.0.0.1', ok));
  const port = free.address().port;
  await new Promise((ok) => free.close(ok));
  const pass = randomUUID() + 'a9';
  assert.ok(process.env.DG_BACKEND_DIR, 'Define DG_BACKEND_DIR');
  const child = spawn(
    process.env.DG_PYTHON || 'python',
    ['tests/browser/fastapi-fixture.py', process.env.DG_BACKEND_DIR, String(port)],
    {
      env: { ...process.env, DG_FIXTURE_PASSWORD: pass, PYTHONDONTWRITEBYTECODE: '1' },
      stdio: ['ignore', 'ignore', 'pipe'],
    },
  );
  let log = '';
  child.stderr.on('data', (c) => (log += c));
  t.after(() => child.kill());
  process.env.DG_TEST_API = 'http://127.0.0.1:' + port;
  let ready = false;
  for (let i = 0; i < 80; i++) {
    if (child.exitCode !== null) break;
    try {
      ready = (await fetch(process.env.DG_TEST_API + '/health')).ok;
      if (ready) break;
    } catch {}
    await wait(100);
  }
  assert.ok(ready, log);
  const server = await frontendServer();
  t.after(() => server.close());
  const browser = await chromium.launch({
    executablePath: process.env.CHROME_PATH || undefined,
    args: ['--no-sandbox', '--disable-dev-shm-usage'],
  });
  t.after(() => browser.close());
  const page = await browser.newPage({ viewport: { width: 1366, height: 768 }, reducedMotion: 'reduce' });
  const errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  page.setDefaultTimeout(6000);
  const preview = process.env.DG_PREVIEW;
  const capture = async (name) => {
    if (!preview) return;
    await page.waitForLoadState('networkidle');
    await page.evaluate(() => document.fonts.ready);
    await page.evaluate(() => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done))));
    await page.waitForFunction(() => document.querySelectorAll('main dg-skeleton').length === 0);
    assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), name);
    await page.evaluate(() => window.scrollTo(0, 0));
    await mkdir(preview, { recursive: true });
    await page.screenshot({ path: preview + '/' + name + '.png', animations: 'disabled' });
  };
  const nav = async (name) =>
    page.locator('aside nav').getByRole('link', { name, exact: true }).click();
  const login = async (id, pwd) => {
    await page.waitForURL('**/login');
    await page.locator('app-login form.ng-invalid,app-login form.ng-valid').waitFor();
    await page.evaluate(
      () => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done))),
    );
    await page.locator('#email').fill(id);
    await page.locator('#password').fill(pwd);
    await page.waitForFunction(
      () =>
        document.querySelector('#email')?.classList.contains('ng-valid') &&
        document.querySelector('#password')?.classList.contains('ng-valid'),
    );
    await page.getByRole('button', { name: 'Iniciar sesión' }).click();
  };
  const logout = async () => {
    await page.getByRole('button', { name: 'Cerrar sesión', exact: true }).first().click();
    await page.waitForURL('**/login');
  };
  await page.goto(server.url + '/login');
  await capture('01-acceso');
  await login('user1@example.com', 'incorrecta');
  await page.getByRole('alert').first().waitFor();
  await login('user1@example.com', pass);
  await page.waitForURL('**/admin/dashboard');
  await page.getByRole('region', { name: 'Indicadores principales' }).waitFor();
  await capture('02-resumen');
  await page.getByLabel('Cambiar tema visual').click();
  await page.getByRole('menuitemradio', { name: /Oscuro/i }).click();
  await capture('03-resumen-oscuro');
  for (const width of [360, 390, 768, 1024, 1366, 1440, 1920]) {
    await page.setViewportSize({ width, height: 768 });
    assert.ok(
      await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth),
      'Resumen ' + width,
    );
    if (width === 390) await capture('04-resumen-movil');
  }
  await page.setViewportSize({ width: 1366, height: 768 });
  await page.getByLabel('Cambiar tema visual').click();
  await page.getByRole('menuitemradio', { name: /Claro/i }).click();
  await nav('Productos');
  await page.locator('tbody').getByText('Pastel', { exact: true }).waitFor();
  await capture('05-productos');
  await nav('Inventario');
  await capture('06-inventario');
  await nav('Ventas');
  await capture('07-ventas');
  await nav('Administradores');
  await page.getByText('user1@example.com', { exact: true }).waitFor();
  await capture('08-administradores');
  await page.getByRole('button', { name: 'Registrar administrador' }).click();
  const adminForm = page.getByRole('dialog', { name: 'Registrar cuenta' });
  await adminForm.getByLabel('Nombre', { exact: true }).fill('Administración');
  await adminForm.getByLabel('Apellido', { exact: true }).fill('Local');
  await adminForm.getByLabel('Nombre de usuario').fill('admin.local');
  await adminForm.getByRole('button', { name: 'Guardar cuenta' }).click();
  const receipt = page.getByRole('dialog', { name: 'Código de entrega personal' });
  await receipt.locator('code').waitFor();
  await page
    .context()
    .grantPermissions(['clipboard-read', 'clipboard-write'], { origin: server.url });
  await receipt.getByRole('button', { name: 'Copiar código' }).click();
  assert.ok(
    await page.evaluate(
      async () =>
        (await navigator.clipboard.readText()) ===
        document.querySelector('dialog[open] code').textContent.trim(),
    ),
  );
  await receipt.getByRole('button', { name: 'Cerrar' }).click();
  await nav('Empleados');
  await page.locator('tbody').getByText('E2', { exact: true }).waitFor();
  await capture('09-empleados');
  const dialog = page.locator('dialog.account-dialog[open]');
  const worker = 'operador.local';
  await page.getByRole('button', { name: 'Registrar empleado' }).click();
  await dialog.getByLabel('Nombre', { exact: true }).fill('Operador');
  await dialog.getByLabel('Apellido', { exact: true }).fill('Local');
  await dialog.getByLabel('Nombre de usuario').fill(worker);
  await dialog.getByLabel('Puesto').fill('Caja');
  await dialog.getByLabel('Sucursal').selectOption({ label: 'Sucursal 1' });
  for (const label of ['Vender', 'Operar caja', 'Gestionar pedidos', 'Repartir'])
    await dialog.getByLabel(label, { exact: true }).check();
  await dialog.getByRole('button', { name: 'Guardar cuenta' }).click();
  await dialog.locator('code').waitFor();
  const activation = await dialog.locator('code').innerText();
  assert.match(activation, /^(?:[A-F0-9]{4}-){7}[A-F0-9]{4}$/);
  await dialog.getByRole('button', { name: 'Cerrar' }).click();
  await logout();
  await page.getByRole('link', { name: 'Activar mi cuenta' }).click();
  await page.getByRole('heading', { name: 'Activar mi cuenta' }).waitFor();
  await capture('10-activacion');
  async function consume(code, pwd) {
    await page.locator('[formcontrolname=identifier]').fill(worker);
    await page.locator('[formcontrolname=codigo]').fill(code);
    await page.locator('[formcontrolname=password]').fill(pwd);
    await page.locator('[formcontrolname=confirm]').fill(pwd);
    await page.locator('main form button[type=submit]').click();
    await page.getByRole('status').filter({ hasText: 'Ya puedes iniciar sesión' }).waitFor();
    await page.getByRole('link', { name: 'Volver a iniciar sesión' }).click();
  }
  await consume(activation, pass);
  await login(worker, pass);
  await page.waitForURL('**/empleado/pos');
  const oper = async (name) => {
    const menu = page.locator('button.mobile-menu');

    if (await menu.isVisible()) {
      if ((await menu.getAttribute('aria-expanded')) !== 'true') {
        await menu.click();
      }
    }

    await page.locator('#employee-navigation')
      .getByRole('link', { name, exact: true })
      .click();
  };
  const confirm = (name = 'Confirmar') =>
    page.getByRole('dialog').getByRole('button', { name, exact: true }).click();
  async function internal(path) {
    await page.evaluate((path) => {
      history.pushState(null, '', path);
      dispatchEvent(new PopStateEvent('popstate'));
    }, path);
  }
  async function call(path, method, body, token) {
    const res = await fetch(process.env.DG_TEST_API + path, {
      method,
      headers: {
        'content-type': 'application/json',
        ...(token ? { Authorization: 'Bearer ' + token } : {}),
        'Idempotency-Key': randomUUID(),
      },
      body: body ? JSON.stringify(body) : undefined,
    });
    assert.ok(res.ok, path + ' ' + res.status + ' ' + (res.ok ? '' : await res.text()));
    return res.json();
  }
  await oper('Mi caja');
  await page.getByLabel('Fondo inicial').fill('100.00');
  await page.getByRole('button', { name: 'Abrir turno' }).click();
  await confirm();
  await page.getByText(/Efectivo esperado/).waitFor();
  await capture('11-caja');
  await oper('Punto de venta');
  await page.getByRole('button', { name: /Agregar Pastel/ }).waitFor();
  await capture('11-pos');
  await page.setViewportSize({ width: 390, height: 844 });
  await capture('12-pos-movil');
  await page.setViewportSize({ width: 1366, height: 768 });
  const charges = [];
  let drop = true;
  await page.route('**/api/pos/checkout', async (route) => {
    const req = route.request();
    charges.push({ key: req.headers()['idempotency-key'], body: req.postDataJSON() });
    if (drop) {
      drop = false;
      const response = await route.fetch();
      assert.equal(response.status(), 201);
      await route.abort('failed');
    } else await route.continue();
  });
  await page.getByRole('button', { name: /Agregar Pastel/ }).click();
  await page.getByRole('button', { name: 'Pausar venta', exact: true }).click();
  await page.getByText(/Venta pausada correctamente/).waitFor();
  const tickets = [];
  for (let i = 0; i < 2; i++) {
    if (i === 0) await page.getByRole('button', { name: /Agregar Pastel/ }).click();
    else {
      await page.getByRole('button', { name: 'Ver pausadas', exact: true }).click();
      await page.getByRole('button', { name: 'Recuperar', exact: true }).click();
    }
    await page.getByRole('button', { name: /^Cobrar/ }).click();
    await page.getByLabel('Efectivo recibido').fill('50.00');
    await page.getByText('Cambio a entregar', { exact: true }).locator('../..').getByText(/20.00/).waitFor();
    if (!i) await capture('13-cobro');
    const button = page.getByRole('button', { name: 'Confirmar cobro' });
    if (!i) {
      await button.evaluate((el) => {
        el.click();
        el.click();
      });
      await page.getByRole('button', { name: 'Recuperar cobro', exact: true }).click();
    } else await button.click();
    await page.getByRole('heading', { name: '¡Pago confirmado!', exact: true }).waitFor();

    const receipt = page.locator('main').getByText(
      /^\s*Ticket\s+TIC-\d+\s*$/,
    );

    await receipt.waitFor({ state: 'visible' });

    const folio = (await receipt.innerText()).match(/TIC-\d+/);

    assert.ok(folio, 'El ticket debe tener un folio válido');

    tickets.push(folio[0]);
    if (!i) await capture('14-ticket');
    await page.getByRole('button', { name: 'Nueva venta' }).click();
  }
  assert.notEqual(tickets[0], tickets[1]);
  assert.equal(charges.length, 3);
  assert.deepEqual(charges[0], charges[1]);
  assert.notEqual(charges[1].key, charges[2].key);
  await oper('Mi caja');
  await page.getByText(/Efectivo esperado.*160.00/).waitFor();
  await page.getByRole('button', { name: /Cerrar turno/ }).click();

  const closeForm = page.locator('form.modal-form');

  await closeForm.waitFor({ state: 'visible' });

  await closeForm.getByLabel(/Efectivo contado/).fill('160.00');

  await closeForm.getByRole('button', {
    name: 'Confirmar cierre',
    exact: true,
  }).click();

  await confirm();

  await page.locator('.closing-success').waitFor({
    state: 'visible',
  });

  const closing = page.locator('.closing-success');

  assert.match(
    await closing.innerText(),
    /Diferencia\s*\$?0\.00/,
    'El cierre debe finalizar sin diferencias',
  );
  const clientToken = (
    await call('/auth/login', 'POST', { identifier: 'user3@example.com', password: pass })
  ).access_token;
  const quote = await call(
    '/movil/cotizaciones',
    'POST',
    {
      modalidad: 'RECOGIDA',
      sucursal_id: 1,
      productos: [{ producto_id: 1, cantidad: 1 }],
      metodo: 'SPEI',
    },
    clientToken,
  );
  const order = await call(
    '/movil/checkout',
    'POST',
    { cotizacion_id: quote.cotizacion_id },
    clientToken,
  );
  const payment = await call(
    '/pagos',
    'POST',
    {
      pedido_id: order.pedido_id,
      metodo: 'SPEI',
      monto: quote.total,
      referencia: 'Comprobante de prueba local',
    },
    clientToken,
  );
  await internal('/empleado/payments?id=' + payment.id);
  await page.getByRole('button', { name: 'Verificar pago', exact: true }).click();
  const pay = page.getByRole('dialog');
  await pay.getByLabel('Motivo').fill('Abono verificado en prueba local');
  await pay.getByRole('checkbox').check();
  await pay.getByRole('button', { name: 'Revisar operación' }).click();
  await pay.getByRole('button', { name: /Confirmar/ }).click();
  await page.getByText('Pago confirmado', { exact: true }).first().waitFor();
  await internal('/empleado/orders?pedido=' + order.pedido_id);
  async function advance(phase, cod = false) {
    await page
      .locator('main')
      .getByText('Consultando pedido…', { exact: true })
      .waitFor({ state: 'hidden' });
    await page.getByLabel('Siguiente estado').selectOption(phase);
    if (phase === 'ENTREGA_FALLIDA')
      await page.getByLabel('Motivo', { exact: true }).fill('Destinatario ausente');
    if (cod && phase === 'ENTREGADO') await page.getByLabel('Efectivo recibido').fill('50.00');
    await page.getByRole('button', { name: 'Actualizar estado' }).click();
    await confirm();
  }
  async function advanceStore(phase) {
    await advance(phase);
    await page
      .locator('.order-detail-head dg-badge')
      .getByText(phase, { exact: true })
      .waitFor();
  }
  for (const phase of ['PREPARANDO', 'LISTO_PARA_RECOGER', 'ENTREGADO']) await advanceStore(phase);
  await capture('17-pedido');
  assert.ok(
    (await call('/movil/pedidos/' + order.pedido_id, 'GET', undefined, clientToken)).ticket_id,
  );
  const adminToken = (
    await call('/auth/login', 'POST', { identifier: 'user1@example.com', password: pass })
  ).access_token;
  const workerToken = (await call('/auth/login', 'POST', { identifier: worker, password: pass }))
    .access_token;
  const profile = await call('/auth/me', 'GET', undefined, workerToken);
  await call(
    '/administracion/sucursales/1/reparto',
    'PUT',
    {
      habilitada: true,
      max_km: '2',
      contra_entrega: true,
      tarifas: [{ desde: '0', hasta: '2', tarifa: '10' }],
      horarios: Array.from({ length: 7 }, (_, dia) => ({
        dia,
        inicio: '00:00',
        fin: '23:59:59.999999',
      })),
    },
    adminToken,
  );
  const address = await call(
    '/mis-domicilios',
    'POST',
    {
      alias: 'Prueba',
      destinatario: 'Cliente local',
      telefono: '0000000000',
      calle: 'Calle de prueba',
      exterior: '1',
      colonia: 'Centro',
      municipio: 'Prueba',
      estado: 'Campeche',
      codigo_postal: '00000',
      latitud: '20',
      longitud: '-90',
    },
    clientToken,
  );
  const deliveryQuote = await call(
    '/movil/cotizaciones',
    'POST',
    {
      modalidad: 'DOMICILIO',
      metodo: 'CONTRA_ENTREGA',
      domicilio_id: address.id,
      productos: [{ producto_id: 1, cantidad: 1 }],
    },
    clientToken,
  );
  const delivery = await call(
    '/movil/checkout',
    'POST',
    { cotizacion_id: deliveryQuote.cotizacion_id },
    clientToken,
  );
  await oper('Mi caja');
  await page.waitForURL('**/empleado/cash');
  await internal('/empleado/orders?pedido=' + delivery.pedido_id);
  await page.getByLabel('ID del empleado repartidor').fill(String(profile.empleado_id));
  await page.getByRole('button', { name: 'Asignar repartidor' }).click();
  await confirm();
  for (const phase of ['CONFIRMADO', 'PREPARANDO', 'LISTO_PARA_ENVIO']) await advanceStore(phase);
  const record = await call('/movil/pedidos/' + delivery.pedido_id, 'GET', undefined, clientToken);
  await oper('Mis entregas');
  for (const phase of ['EN_CAMINO', 'ENTREGA_FALLIDA', 'EN_CAMINO', 'ENTREGADO']) {
    await page.getByRole('button', { name: new RegExp(record.folio) }).click();
    await advance(phase, true);
    await page.getByRole('heading', { name: 'Entregas asignadas' }).waitFor();
  }
  const completed = await call(
    '/movil/pedidos/' + delivery.pedido_id,
    'GET',
    undefined,
    clientToken,
  );
  assert.equal(completed.estado, 'ENTREGADO');
  assert.equal(Number(completed.cambio), 10);
  const settleShift = await call(
    '/pos/sesiones',
    'POST',
    { caja_id: 1, fondo: '0.00' },
    workerToken,
  );
  await page.getByRole('link', { name: 'Ir a mi perfil' }).click();
  await page.getByLabel('Teléfono', { exact: true }).fill('9810000000');
  await page.getByRole('button', { name: 'Guardar cambios' }).click();
  const profileFeedback = page.locator('.feedback-success');

  await profileFeedback.waitFor({ state: 'visible' });

  assert.match(
    await profileFeedback.innerText(),
    /Cambios guardados/,
  );

  const updatedProfile = await call(
    '/auth/me',
    'GET',
    undefined,
    workerToken,
  );

  assert.equal(
    updatedProfile.telefono,
    '9810000000',
    'El teléfono debe persistir en el backend',
  );
  await capture('15-perfil');
  await logout();
  await login('user1@example.com', pass);
  await page.waitForURL('**/admin/dashboard');
  await page.locator('dg-area-line-chart svg').first().waitFor();
  await capture('16-resumen-con-venta');
  await internal('/admin/mobile-orders?pedido=' + delivery.pedido_id);
  await page.getByLabel('Turno de caja abierto').fill(String(settleShift.id));
  await page.getByLabel('Referencia de recepción').fill('Recepción local de prueba');
  await page.getByRole('button', { name: 'Conciliar efectivo' }).click();
  await confirm();
  await page.getByRole('status').filter({ hasText: 'Operación confirmada para' }).waitFor();
  const storeSales = await call(
    '/ventas?empleado_id=' + profile.empleado_id,
    'GET',
    undefined,
    adminToken,
  );
  const physical = storeSales.ventas.find((s) => s.tipo === 'FISICA');
  assert.ok(physical);
  await internal('/admin/sales?id=' + physical.id);
  await page.getByRole('button', { name: 'Devoluciones de mostrador' }).click();
  await page.getByLabel(/Pastel.*Vendidas/).fill('1');
  await page.getByLabel('Turno abierto de la sucursal').fill(String(settleShift.id));
  await page.getByLabel('Motivo', { exact: true }).fill('Producto dañado en prueba local');
  await page.getByRole('button', { name: 'Registrar devolución' }).click();
  await confirm('Confirmar devolución');
  await page.getByText('Devolución confirmada', { exact: true }).waitFor();
  const refunds = await call(
    '/pos/ventas/' + physical.id + '/devoluciones',
    'GET',
    undefined,
    adminToken,
  );
  assert.equal(refunds.length, 1);
  assert.equal(Number(refunds[0].importe), 30);
  const detailDrawer = page.getByRole('dialog', { name: 'Detalle de la operación' });

  await detailDrawer.getByRole('button', { name: 'Cerrar detalle' }).click();

  await detailDrawer.waitFor({ state: 'hidden' });

  await nav('Auditoría');
  await page.getByLabel('ID del registro').fill(String(physical.id));
  await page.getByRole('button', { name: 'Consultar historial' }).click();
  await page.getByText('Devolución ' + refunds[0].id, { exact: true }).waitFor();
  await nav('Reportes');
  await page.getByRole('button', { name: 'Ventas por canal' }).click();
  await page.getByText('Envíos cobrados', { exact: true }).first().waitFor();
  const settlement = await call(
    '/pos/sesiones/' + settleShift.id + '/cerrar',
    'POST',
    { contado: '10.00' },
    adminToken,
  );
  assert.equal(Number(settlement.diferencia), 0);

  await nav('Empleados');
  const openWorker = async () => {
    await page.locator('tr').filter({ hasText: worker }).getByRole('button').click();
  };
  const action = async (name) => {
    await dialog.getByRole('button', { name, exact: true }).click();
    await dialog.getByRole('button', { name: 'Confirmar operación' }).click();
    await dialog.getByText('Operación confirmada.').waitFor();
  };
  await openWorker();
  await action('Suspender cuenta');
  await dialog.getByText('Suspendido', { exact: true }).waitFor();
  await dialog.getByRole('button', { name: 'Cerrar' }).click();
  await openWorker();
  await action('Reactivar cuenta');
  await dialog.getByText('Activo', { exact: true }).waitFor();
  await dialog.getByRole('button', { name: 'Cerrar' }).click();
  await openWorker();
  await action('Revocar sesiones');
  await dialog.getByRole('button', { name: 'Cerrar' }).click();
  await openWorker();
  await action('Restablecer acceso');
  const recovery = await dialog.locator('code').innerText();
  await dialog.getByRole('button', { name: 'Cerrar' }).click();
  await logout();
  await page.getByRole('link', {
    name: '¿Olvidaste tu contraseña?',
    exact: true,
  }).click();

  await page.waitForURL('**/restablecer');
  const newPass = randomUUID();
  await consume(recovery, newPass);
  await login(worker, newPass);
  await page.waitForURL('**/empleado/pos');
  assert.deepEqual(errors, []);
  const token = await fetch(process.env.DG_TEST_API + '/auth/login', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email: 'user2@example.com', password: pass }),
  }).then((r) => r.json());
  const denied = await fetch(process.env.DG_TEST_API + '/empleados', {
    headers: { Authorization: 'Bearer ' + token.access_token },
  });
  assert.equal(denied.status, 403);
  assert.equal((await fetch(process.env.DG_TEST_API + '/empleados')).status, 401);
});
