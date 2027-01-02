import { describe, test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';
import { frontendServer } from './server.mjs';
import { openCommerce } from './commerce-fixture.mjs';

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
  const session = await browser.newContext({
    viewport: { width: 1280, height: 900 },
    reducedMotion: 'reduce',
  });
  const page = await session.newPage();
  page.setDefaultTimeout(8000);
  const errors = [];
  page.on('pageerror', (error) => errors.push(error.message));
  t.after(async () => {
    await session.close();
    assert.deepEqual(errors, []);
  });
  return {
    page,
    detail: page.locator('app-commerce > dg-modal dialog'),
    task: page.locator('commerce-action-dialog dialog'),
    ...(await openCommerce(page, server.url, options)),
  };
}
const text = (scope, value) => scope.getByText(value).first().waitFor();
const press = (scope, name) => scope.getByRole('button', { name, exact: true }).click();
const confirmation = (page) => page.locator('dialog[open]:not(.dg-modal)');
const see = async (page, name) => {
  await press(page, 'Ver detalle de ' + name);
  await page.locator('.trade-summary').waitFor();
};
const writes = (calls) =>
  calls.filter((call) => call.method !== 'GET' && !call.path.startsWith('/auth'));
const invalid = (field) =>
  field.evaluate((element) => element.getAttribute('aria-invalid') === 'true');
const review = (task) => press(task, 'Revisar operación');

async function axe(page) {
  await page.addScriptTag({ path: 'node_modules/axe-core/axe.min.js' });
  return page.evaluate(async () =>
    (
      await window.axe.run(document, { runOnly: ['wcag2a', 'wcag2aa', 'wcag21aa'] })
    ).violations.flatMap((v) => v.nodes.map((n) => [v.id, n.target, n.failureSummary])),
  );
}

describe('Comercio', { concurrency: 4 }, () => {
  test('Ventas: filtros, periodo y páginas con los mismos parámetros', async (t) => {
    const { page, calls } = await start(t);
    const last = () => calls.filter((call) => call.path === '/ventas').at(-1).query;
    await text(page, 'Mostrando 1–20 de 23 registros');
    await press(page, 'Siguiente →');
    await text(page, 'Mostrando 21–23 de 23 registros');
    assert.equal(last().get('offset'), '20');
    await page.getByLabel('ID de sucursal').fill('0');
    await press(page, 'Aplicar filtros');
    await text(page, 'Usa un ID mayor que 0.');
    assert.equal(last().get('sucursal_id'), null);
    await page.getByLabel('ID de sucursal').fill('1');
    await page.getByLabel('Estado', { exact: true }).selectOption('CONFIRMADA');
    await press(page, 'Aplicar filtros');
    await text(page, /Mostrando 1–\d de \d registros/);
    assert.equal(last().get('sucursal_id'), '1');
    assert.equal(last().get('estado'), 'CONFIRMADA');
    await press(page, 'Personalizado');
    await page.getByLabel('Fecha inicial').fill('2026-11-20');
    await page.getByLabel('Fecha final').fill('2026-11-10');
    const before = calls.length;
    await press(page, 'Aplicar filtros');
    await text(page, 'La fecha final debe ser igual o posterior a la inicial.');
    assert.equal(calls.length, before);
    await page.getByLabel('Fecha inicial').fill('2026-11-01');
    await press(page, 'Aplicar filtros');
    await page.waitForTimeout(150);
    assert.ok(last().get('desde') && last().get('hasta'));
    await press(page, 'Limpiar');
    await text(page, 'Mostrando 1–20 de 23 registros');
  });

  test('Venta: importes del servidor, pago con referencia y estado pendiente', async (t) => {
    const { page, detail, task, calls } = await start(t);
    await see(page, 'V-000001');
    const totals = await detail.locator('.trade-totals').innerText();
    assert.match(totals, /Subtotal\s+\$720\.50/);
    assert.match(totals, /Total\s+\$720\.50 MXN/);
    await press(detail, 'Registrar pago');
    await review(task);
    await text(task, 'Selecciona el método de pago.');
    await task.getByLabel('Método de pago').selectOption('SPEI');
    await task.getByLabel('Referencia de la operación').fill('AB');
    await review(task);
    await text(task, 'Usa al menos 3 caracteres. Ahora tiene 2.');
    await task.getByLabel('Referencia de la operación').fill('SPEI-7781');
    await review(task);
    await text(task, 'Transferencia SPEI');
    assert.equal(writes(calls).length, 0, 'nada se envía antes de confirmar');
    await press(task, 'Editar datos');
    assert.equal(await task.getByLabel('Referencia de la operación').inputValue(), 'SPEI-7781');
    await review(task);
    await press(task, 'Registrar pago');
    await page.waitForURL('**/admin/payments?id=8');
    await text(detail, 'Pago pendiente de verificación');
    assert.equal(await page.getByText('Pago confirmado').count(), 0);
    const [call] = writes(calls);
    assert.deepEqual(call.body, {
      metodo: 'SPEI',
      referencia: 'SPEI-7781',
      venta_id: 1,
      monto: '720.50',
    });
    assert.ok(call.headers['idempotency-key']);
  });

  test('Pago: solo se anuncia como confirmado cuando el servidor lo aprueba', async (t) => {
    let verdict = 'EN_PROCESO';
    const { page, detail, task, calls, commerce } = await start(t, {
      section: 'payments',
      api: ({ path, method }) => {
        if (method !== 'PATCH' || path !== '/pagos/1/estado' || verdict === 'APROBADO') return;
        return { json: { ...commerce?.lists?.pagos[0], id: 1, estado: verdict } };
      },
    });
    const approve = async () => {
      await press(detail, 'Verificar pago');
      await task.getByLabel('Motivo').fill('Transferencia recibida');
      await review(task);
      await text(task, 'Marca la casilla después de comprobarlo.');
      await task.getByRole('checkbox').check();
      await review(task);
      await text(task, 'Aprobado');
      await press(task, 'Confirmar pago');
      await task.waitFor({ state: 'detached' });
    };
    await see(page, 'Pago #1');
    await text(detail, 'Este pago aún no está confirmado.');
    await approve();
    await text(detail, 'Pago actualizado');
    assert.equal(await page.getByText('Pago confirmado').count(), 0);
    verdict = 'APROBADO';
    await approve();
    await text(detail, 'Pago confirmado');
    await text(detail, 'El servidor confirmó este pago.');
    assert.deepEqual(writes(calls).at(-1).body, {
      motivo: 'Transferencia recibida',
      estado: 'APROBADO',
    });
  });

  test('Pago rechazado por el servidor: conserva los datos y no anuncia éxito', async (t) => {
    const { page, detail, task } = await start(t, {
      section: 'payments',
      api: ({ method }) =>
        method === 'PATCH'
          ? { status: 409, json: { detail: 'El pago ya fue procesado' } }
          : undefined,
    });
    await see(page, 'Pago #1');
    await press(detail, 'Rechazar');
    await task.getByLabel('Motivo').fill('Importe incorrecto');
    await review(task);
    await press(task, 'Rechazar pago');
    await text(task, 'Este pago ya se procesó.');
    await press(task, 'Editar datos');
    assert.equal(await task.getByLabel('Motivo').inputValue(), 'Importe incorrecto');
    assert.equal(await page.getByText('Pago confirmado').count(), 0);
  });

  test('Pedido nuevo: productos, rechazo del cliente junto a su campo y misma carga', async (t) => {
    const { page, detail, task, calls } = await start(t, { section: 'orders' });
    await text(page, 'PED-000001');
    await press(page, 'Nuevo pedido');
    await review(task);
    await text(task, 'Selecciona la sucursal.');
    await text(task, 'Ingresa el cliente.');
    await task.getByLabel('Sucursal').selectOption('2');
    await task.getByLabel('ID del cliente').fill('404');
    await review(task);
    await text(task, 'Agrega al menos un producto al pedido.');
    await task.getByLabel('Producto', { exact: true }).selectOption('3');
    await task.getByLabel('Cantidad').fill('0');
    await press(task, 'Agregar');
    await text(task, 'Escribe una cantidad entera de 1 o más.');
    await task.getByLabel('Cantidad').fill('4');
    await press(task, 'Agregar');
    await text(task, '× 4');
    await task.getByLabel('Producto', { exact: true }).selectOption('3');
    await press(task, 'Agregar');
    await text(task, 'Este producto ya está en el pedido.');
    await task.getByLabel('Producto', { exact: true }).selectOption('');
    await review(task);
    await press(task, 'Registrar pedido');
    await text(task, 'No existe un cliente con este ID.');
    assert.equal(await invalid(task.getByLabel('ID del cliente')), true);
    await text(task, '× 4');
    await task.getByLabel('ID del cliente').fill('12');
    await review(task);
    await press(task, 'Registrar pedido');
    await text(detail, 'Operación registrada');
    assert.deepEqual(writes(calls).at(-1).body, {
      sucursal_id: 2,
      cliente_id: 12,
      productos: [{ producto_id: 3, cantidad: 4 }],
    });
  });

  test('Pedido: búsqueda por número, cancelación confirmada y cambio de estado', async (t) => {
    const { page, detail, task, calls } = await start(t, { section: 'orders' });
    const number = page.getByLabel('Número de pedido');
    await press(page, 'Buscar pedido');
    await text(page, 'Ingresa el número del pedido.');
    await number.fill('PED-999999');
    await press(page, 'Buscar pedido');
    await text(page, 'No existe un pedido con este número.');
    assert.equal(await invalid(number), true);
    await number.fill('PED-000001');
    await press(page, 'Buscar pedido');
    await text(detail, 'Escribir «Felicidades» con crema.');
    await press(detail, 'Cancelar pedido');
    await text(task, 'Se cancelará el pedido y se liberarán las existencias reservadas.');
    assert.equal(writes(calls).length, 0);
    await press(task, 'Volver');
    await task.waitFor({ state: 'detached' });
    assert.equal(writes(calls).length, 0, 'volver no cancela el pedido');
    await press(detail, 'Cerrar detalle');
    await detail.waitFor({ state: 'detached' });
    await see(page, 'PED-000002');
    await press(detail, 'Cambiar a preparando');
    await press(task, 'Actualizar pedido');
    await text(detail, 'Cambiar a listo');
    assert.deepEqual(writes(calls)[0].body, { estado: 'PREPARANDO' });
  });

  test('Factura: errores específicos por campo y misma carga', async (t) => {
    const { page, detail, task, calls } = await start(t);
    await see(page, 'V-000002');
    await press(detail, 'Solicitar factura');
    await review(task);
    await text(task, 'Ingresa el RFC.');
    await task.getByLabel('Tipo de persona').selectOption('FISICA');
    const rfc = task.getByLabel('RFC');
    await rfc.fill('sola900101ab1');
    await text(task, 'Escribe el RFC en mayúsculas.');
    await rfc.fill('SOL900101AB1');
    await text(task, 'El RFC de una persona física tiene 13 caracteres. Ahora tiene 12.');
    await task.getByLabel('Tipo de persona').selectOption('MORAL');
    assert.equal(await invalid(rfc), false, 'el RFC se revisa según el tipo de persona');
    await task.getByLabel('Código postal fiscal').fill('970');
    await text(task, 'El código postal tiene cinco números, por ejemplo 97000.');
    await task.getByLabel('Código postal fiscal').fill('97000');
    await task.getByLabel('Razón social').fill('Solís y Asociados');
    await task.getByLabel('Uso de CFDI').fill('G03');
    await task.getByLabel('Régimen fiscal').fill('601');
    await task.getByLabel('Domicilio fiscal').fill('Calle 60 número 200');
    await task.getByLabel('Correo fiscal').fill('facturas@');
    await review(task);
    await text(task, 'Escribe un correo completo, por ejemplo facturas@empresa.mx.');
    await task.getByLabel('Correo fiscal').fill('facturas@example.org');
    await review(task);
    await text(task, 'Persona moral');
    await press(task, 'Solicitar factura');
    await page.waitForURL('**/admin/invoices?id=4');
    assert.deepEqual(writes(calls)[0].body, {
      tipo_persona: 'MORAL',
      rfc: 'SOL900101AB1',
      razon_social: 'Solís y Asociados',
      uso_cfdi: 'G03',
      codigo_postal_fiscal: '97000',
      regimen_fiscal: '601',
      direccion_fiscal: 'Calle 60 número 200',
      email_fiscal: 'facturas@example.org',
      venta_id: 2,
      cliente_id: 11,
    });
  });

  test('Cancelar una venta cobrada exige motivo, referencia y verificación', async (t) => {
    const { page, detail, task, calls } = await start(t);
    await see(page, 'V-000002');
    await press(detail, 'Cancelar venta');
    await review(task);
    await text(task, 'Ingresa el motivo.');
    await text(task, 'Ingresa la referencia de la devolución.');
    await text(task, 'Marca la casilla después de comprobarlo.');
    await task.getByLabel('Motivo').fill('El cliente desistió');
    await task.getByLabel('Referencia de la devolución').fill('DEV-100');
    await task.getByRole('checkbox').check();
    await review(task);
    await press(task, 'Cancelar venta');
    await text(detail, 'Operación registrada');
    await text(detail, 'Cancelada');
    assert.deepEqual(writes(calls)[0].body, {
      motivo: 'El cliente desistió',
      reembolso_referencia: 'DEV-100',
    });
  });

  test('Devolución: límites, turno cerrado, clave conservada y operación pendiente', async (t) => {
    let down = false;
    const { page, detail, calls } = await start(t, {
      api: ({ path, method }) =>
        down && method === 'POST' && path.endsWith('/devoluciones')
          ? { status: 503, json: {} }
          : undefined,
    });
    await see(page, 'V-000008');
    await press(detail, 'Devoluciones de mostrador');
    await text(detail, 'Producto equivocado');
    const units = detail.locator('[formgroupname=cantidades] input');
    await units.nth(1).fill('3');
    await text(detail, 'Solo se vendieron 2.');
    await units.nth(1).fill('');
    await detail.getByLabel('Turno abierto').fill('9');
    await detail.getByLabel('Motivo').fill('Empaque dañado');
    const register = () => press(detail, 'Registrar devolución');
    await register();
    await text(detail, 'Indica al menos una unidad a devolver.');
    await units.nth(1).fill('1');
    await register();
    await text(confirmation(page), 'Motivo: Empaque dañado');
    assert.equal(writes(calls).length, 0);
    await press(confirmation(page), 'Confirmar devolución');
    await text(detail, 'Este turno ya está cerrado. Usa uno abierto.');
    down = true;
    await detail.getByLabel('Turno abierto').fill('5');
    await register();
    await press(confirmation(page), 'Confirmar devolución');
    await text(detail, 'Consulta el estado antes de reintentar.');
    await units.nth(1).fill('2');
    await register();
    await press(confirmation(page), 'Confirmar devolución');
    await text(detail, 'Concilia el reembolso pendiente antes de modificar sus datos.');
    down = false;
    await units.nth(1).fill('1');
    await register();
    await press(confirmation(page), 'Confirmar devolución');
    await text(detail, 'Devolución confirmada');
    const sent = writes(calls);
    assert.equal(sent.length, 3);
    assert.equal(sent[1].headers['idempotency-key'], sent[2].headers['idempotency-key']);
    assert.deepEqual(sent[2].body, {
      sesion_id: 5,
      productos: [{ producto_id: 2, cantidad: 1 }],
      motivo: 'Empaque dañado',
    });
  });

  test('Operación de pedidos: estado, repartidor y conciliación', async (t) => {
    const { page, calls } = await start(t, { section: 'mobile-orders' });
    await page.getByRole('button', { name: /^Ver PED-000001/ }).click();
    await text(page, 'Portón blanco, frente al parque.');
    await press(page, 'Actualizar estado');
    await text(page, 'Selecciona el siguiente estado.');
    await page.getByLabel('Siguiente estado').selectOption('CANCELADO');
    await press(page, 'Actualizar estado');
    await text(page, 'Explica por qué se cancela el pedido.');
    await page.getByLabel('Siguiente estado').selectOption('CONFIRMADO');
    await press(page, 'Actualizar estado');
    await press(confirmation(page), 'Confirmar');
    await text(page, 'Operación confirmada para PED-000001');
    await page.getByLabel('ID del empleado repartidor').fill('99');
    await press(page, 'Asignar repartidor');
    await press(confirmation(page), 'Confirmar');
    await text(page, 'No hay un repartidor activo con este ID en la sucursal.');
    assert.equal(await invalid(page.getByLabel('ID del empleado repartidor')), true);
    await press(page, '← Volver a la lista');
    await page.getByRole('button', { name: /^Ver PED-000002/ }).click();
    await page.getByLabel('Turno de caja abierto').fill('5');
    await page.getByLabel('Referencia de recepción').fill('CORTE-5');
    await press(page, 'Conciliar efectivo');
    await press(confirmation(page), 'Confirmar');
    await text(page, 'Operación confirmada para PED-000002');
    assert.deepEqual(
      writes(calls).map((call) => [call.path, call.body]),
      [
        ['/operacion/pedidos/1/estado', { estado: 'CONFIRMADO' }],
        ['/operacion/pedidos/1/repartidor', { empleado_id: 99 }],
        ['/operacion/pedidos/2/conciliar/5', { referencia: 'CORTE-5' }],
      ],
    );
  });

  test('Carga con esqueleto, error y reintento en lista, detalle e historial', async (t) => {
    let failing = '/tickets';
    const { page, detail } = await start(t, {
      section: 'invoices',
      api: async ({ path }) => {
        if (!path.startsWith('/facturas')) return;
        await new Promise((resolve) => setTimeout(resolve, 200));
        if (path === failing) return { status: 500, json: {} };
      },
    });
    await text(page, 'Andrea Solís Pérez');
    failing = '/facturas';
    await press(page, 'Aplicar filtros');
    await page.locator('dg-skeleton .dg-loading').first().waitFor();
    await page.getByRole('button', { name: 'Reintentar' }).waitFor();
    failing = '/facturas/2';
    await press(page, 'Reintentar');
    await press(page, 'Ver detalle de Solicitud #2');
    await detail.locator('dg-skeleton .dg-loading').waitFor();
    await detail.getByRole('button', { name: 'Reintentar' }).waitFor();
    failing = '/facturas/2/historial';
    await press(detail, 'Reintentar');
    await text(detail, 'CFDI-2211');
    await detail.getByRole('button', { name: 'Reintentar' }).waitFor();
    failing = '';
    await press(detail, 'Reintentar');
    await detail.locator('.trade-timeline').waitFor();
    await page.keyboard.press('Escape');
    await detail.waitFor({ state: 'detached' });
    // La dirección se actualiza con la navegación, justo después de cerrar el panel.
    await page.waitForFunction(() => location.search === '');
  });

  test('Ticket: se genera desde la venta y se abre su comprobante', async (t) => {
    const { page, detail, calls } = await start(t);
    await see(page, 'V-000008');
    await press(detail, 'Obtener ticket');
    await page.waitForURL('**/admin/tickets?id=8');
    await text(detail, 'Comprobante comercial sin validez fiscal.');
    assert.equal(writes(calls)[0].path, '/tickets/venta/8');
  });

  for (const theme of ['light', 'dark', 'cocoa', 'burgundy'])
    test(`Accesible y sin desbordamiento de 320 a 1440 px: ${theme}`, async (t) => {
      const { page, detail, task } = await start(t, { theme, section: 'payments' });
      const go = async (section) => {
        await page
          .locator(`a[href="/admin/${section}"]`)
          .first()
          .evaluate((element) => element.click());
        await page.waitForURL('**/admin/' + section);
        await page.locator('.list-table').first().waitFor();
      };
      const audit = async (view) => {
        for (const width of [320, 390, 768, 1024, 1440]) {
          await page.setViewportSize({ width, height: 900 });
          await page.waitForTimeout(120);
          const wide = await page.evaluate(() =>
            [
              document.documentElement,
              ...document.querySelectorAll('.list-table, .dg-modal .dg-body'),
            ]
              .map((box) => box.scrollWidth - box.clientWidth)
              .filter((extra) => extra > 1),
          );
          assert.deepEqual(wide, [], `${view} ${width}: desbordamiento`);
          if (width === 320 || width === 1440)
            assert.deepEqual(await axe(page), [], `${view} ${width}`);
        }
      };
      await page.locator('.trade-metrics').waitFor();
      await press(page, 'Conciliación de Mercado Pago');
      await page.locator('.trade-fold summary').click();
      await audit('pagos');
      await go('sales');
      await see(page, 'V-000008');
      await press(detail, 'Devoluciones de mostrador');
      await detail.getByLabel('Motivo').fill('a');
      await press(detail, 'Registrar devolución');
      await detail.locator('.trade-timeline').waitFor();
      await audit('venta y devolución');
      await press(detail, 'Cerrar detalle');
      await detail.waitFor({ state: 'detached' });
      await see(page, 'V-000002');
      await press(detail, 'Solicitar factura');
      await review(task);
      await audit('solicitud de factura');
      await press(task, 'Volver');
      await task.waitFor({ state: 'detached' });
      await press(detail, 'Cerrar detalle');
      await detail.waitFor({ state: 'detached' });
      await go('orders');
      await press(page, 'Nuevo pedido');
      await task.getByLabel('Sucursal').selectOption('1');
      await task.getByLabel('ID del cliente').fill('12');
      await task.getByLabel('Producto', { exact: true }).selectOption('1');
      await press(task, 'Agregar');
      await audit('pedido nuevo');
      await review(task);
      await audit('revisión del pedido');
      await press(task, 'Editar datos');
      await press(task, 'Volver');
      await task.waitFor({ state: 'detached' });
      await go('mobile-orders');
      await audit('operación de pedidos');
      await page.getByRole('button', { name: /^Ver PED-000001/ }).click();
      await page.locator('.trade-timeline').waitFor();
      await audit('detalle operativo');
    });
});
