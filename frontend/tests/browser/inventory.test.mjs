import { describe, test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';
import { frontendServer } from './server.mjs';
import { openInventory } from './inventory-fixture.mjs';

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
    dialog: page.locator('dialog.dg-modal'),
    ...(await openInventory(page, server.url, options)),
  };
}
const text = (scope, value) => scope.getByText(value).first().waitFor();
const press = (scope, name) => scope.getByRole('button', { name, exact: true }).click();
const confirmation = (page) => page.locator('dialog[open]:not(.dg-modal)');
const see = async (page, name) => {
  await press(page, 'Ver inventario de ' + name);
  await page.locator('.inv-stats').waitFor();
};
const writes = (calls) =>
  calls.filter((call) => call.method !== 'GET' && call.path.startsWith('/inventario'));
const product = (dialog) => dialog.getByRole('combobox', { name: 'Producto' });
const option = (dialog, name) => dialog.getByRole('option', { name });
const marked = (field) =>
  field.evaluate((element) => element.getAttribute('aria-invalid') === 'true');

async function axe(page) {
  await page.addScriptTag({ path: 'node_modules/axe-core/axe.min.js' });
  return page.evaluate(async () =>
    (
      await window.axe.run(document, { runOnly: ['wcag2a', 'wcag2aa', 'wcag21aa'] })
    ).violations.flatMap((v) => v.nodes.map((n) => [v.id, n.target, n.failureSummary])),
  );
}

describe('Inventario', { concurrency: 4 }, () => {
  test('El listado filtra y pagina con los mismos parámetros', async (t) => {
    const { page, calls } = await start(t);
    const last = () => calls.filter((call) => call.path === '/inventarios').at(-1).query;
    await text(page, '1–15 de 34');
    await press(page, 'Siguiente →');
    await text(page, '16–30 de 34');
    assert.equal(last().get('offset'), '15');
    await page.locator('.list-filters select').first().selectOption({ label: 'Sucursal Norte' });
    await text(page, '1–15 de 17');
    assert.equal(last().get('sucursal_id'), '2');
    await page.getByLabel('Disponibilidad').selectOption({ label: 'Solo stock bajo' });
    await text(page, 'Agotado');
    assert.equal(last().get('solo_bajo_stock'), 'true');
    await page.getByPlaceholder('Nombre, SKU o ID').fill('inexistente');
    await text(page, 'Sin coincidencias');
    await press(page, 'Limpiar');
    await text(page, '1–15 de 34');
  });

  test('Crear inventario: buscador con teclado, existencia repetida y mismo contrato', async (t) => {
    const { page, dialog, calls } = await start(t);
    await text(page, '1–15 de 34');
    await press(page, 'Crear inventario');
    assert.equal(await product(dialog).isDisabled(), true);
    await press(dialog, 'Revisar inventario');
    await text(dialog, 'Selecciona una sucursal.');
    await dialog.getByLabel('Sucursal').selectOption({ label: 'Sucursal Norte' });
    await press(dialog, 'Revisar inventario');
    await text(dialog, 'Busca un producto y elígelo de la lista.');
    await product(dialog).fill('avena');
    await option(dialog, 'Galleta de avena 7').waitFor();
    assert.equal(await marked(product(dialog)), false, 'sin error mientras se busca');
    assert.equal(calls.at(-1).query.get('busqueda'), 'avena');
    await product(dialog).press('Escape');
    await option(dialog, 'Galleta de avena 7').waitFor({ state: 'hidden' });
    assert.equal(await dialog.isVisible(), true, 'Escape cierra solo la lista');
    await dialog.getByLabel('Stock mínimo').focus();
    await text(dialog, 'Elige un producto de la lista de resultados.');
    await product(dialog).press('ArrowDown');
    await product(dialog).press('Enter');
    assert.equal(await product(dialog).inputValue(), 'Galleta de avena 7');
    await text(dialog, 'SKU PROD-00007');
    await dialog.getByLabel('Stock mínimo').fill('1.5');
    await text(dialog, 'Usa un número entero, sin decimales.');
    await dialog.getByLabel('Stock mínimo').fill('4');
    await press(dialog, 'Revisar inventario');
    await text(confirmation(page), 'Galleta de avena 7 comenzará con 0 unidades');
    assert.equal(writes(calls).length, 0, 'nada se envía antes de confirmar');
    await press(confirmation(page), 'Crear inventario');
    await text(dialog, 'Este producto ya tiene inventario en la sucursal.');
    assert.equal(await marked(product(dialog)), true);
    assert.equal(await dialog.getByLabel('Stock mínimo').inputValue(), '4');
    await press(dialog, 'Cambiar producto');
    await product(dialog).fill('PROD-00020');
    await option(dialog, 'PROD-00020').click();
    await press(dialog, 'Revisar inventario');
    await press(confirmation(page), 'Crear inventario');
    await dialog.waitFor({ state: 'hidden' });
    await text(page, 'Rosca de temporada 20');
    assert.deepEqual(writes(calls).at(-1).body, {
      sucursal_id: 2,
      producto_id: 20,
      stock_minimo: 4,
    });
  });

  test('La búsqueda de productos informa el fallo y permite reintentar', async (t) => {
    let failing = false;
    const { page, dialog } = await start(t, {
      api: ({ path }) => (failing && path === '/productos' ? { status: 500, json: {} } : undefined),
    });
    await text(page, '1–15 de 34');
    await press(page, 'Crear inventario');
    await dialog.getByLabel('Sucursal').selectOption({ label: 'Sucursal Altabrisa' });
    failing = true;
    await product(dialog).fill('concha');
    await dialog.getByRole('button', { name: 'Reintentar búsqueda' }).waitFor();
    failing = false;
    await press(dialog, 'Reintentar búsqueda');
    await option(dialog, 'Concha de vainilla 6').click();
    assert.equal(await product(dialog).inputValue(), 'Concha de vainilla 6');
  });

  test('Entrada y salida: resultado estimado, confirmación, clave única e historial', async (t) => {
    const { page, dialog, calls } = await start(t);
    await see(page, 'Concha de vainilla, Sucursal Centro');
    await press(page, 'Registrar entrada');
    const amount = dialog.getByLabel('Cantidad');
    await press(dialog, 'Revisar operación');
    await text(dialog, 'Escribe la cantidad con números.');
    for (const [value, message] of [
      ['0', 'Escribe al menos 1 unidad.'],
      ['-2', 'El número no puede ser negativo.'],
      ['2147483647', 'Puedes agregar hasta 2,147,483,644 unidades.'],
    ]) {
      await amount.fill(value);
      await text(dialog, message);
    }
    await amount.fill('9');
    await text(dialog, '12 unidades');
    await press(dialog, 'Revisar operación');
    await text(confirmation(page), 'Existencias: 3 → 12.');
    await press(confirmation(page), 'Cancelar');
    assert.equal(writes(calls).length, 0);
    assert.equal(await amount.inputValue(), '9');
    await press(dialog, 'Revisar operación');
    await press(confirmation(page), 'Registrar entrada');
    await dialog.waitFor({ state: 'hidden' });
    await text(page.locator('.inv-stats'), '12');
    await text(page.locator('.list-table'), 'Entrada');
    const [entry] = writes(calls);
    assert.deepEqual(entry.body, { cantidad: 9, tipo: 'entrada' });
    assert.ok(entry.headers['idempotency-key']);
    await press(page, 'Registrar salida');
    await amount.fill('13');
    await text(dialog, 'Solo hay 12 unidades. Reduce la cantidad.');
    await amount.fill('12');
    await dialog.getByLabel('Motivo').fill('  Merma  ');
    await press(dialog, 'Revisar operación');
    await text(confirmation(page), 'Motivo: Merma');
    await press(confirmation(page), 'Registrar salida');
    await dialog.waitFor({ state: 'hidden' });
    await text(page.locator('.inv-title'), 'Agotado');
    assert.deepEqual(writes(calls).at(-1).body, { motivo: 'Merma', cantidad: 12, tipo: 'salida' });
  });

  test('Ajuste y mínimo validan sus reglas y envían el mismo contrato', async (t) => {
    const { page, dialog, calls } = await start(t);
    await see(page, 'Concha de vainilla, Sucursal Centro');
    await press(page, 'Ajustar existencias');
    await dialog.getByLabel('Existencia final').fill('3');
    await text(dialog, 'Ya hay 3 unidades. Escribe un total diferente.');
    await dialog.getByLabel('Existencia final').fill('0');
    await press(dialog, 'Revisar operación');
    await text(dialog, 'Explica por qué se corrigen las existencias.');
    await dialog.getByLabel('Motivo').fill('   ');
    await text(dialog, 'No uses solo espacios.');
    await dialog.getByLabel('Motivo').fill('Conteo');
    await press(dialog, 'Revisar operación');
    await text(confirmation(page), 'Las existencias pasarán de 3 a 0 unidades.');
    await press(confirmation(page), 'Ajustar existencias');
    await dialog.waitFor({ state: 'hidden' });
    assert.deepEqual(writes(calls)[0].body, {
      motivo: 'Conteo',
      cantidad_final: 0,
      tipo: 'ajuste',
    });
    await press(page, 'Modificar mínimo');
    assert.equal(await dialog.getByLabel('Stock mínimo').inputValue(), '5');
    await dialog.getByLabel('Stock mínimo').fill('8');
    await press(dialog, 'Revisar cambio');
    await press(confirmation(page), 'Modificar mínimo');
    await dialog.waitFor({ state: 'hidden' });
    assert.deepEqual(writes(calls)[1].body, { stock_minimo: 8 });
  });

  test('Traspaso: el rechazo marca el destino y conserva lo escrito', async (t) => {
    const { page, dialog, inventory } = await start(t);
    await see(page, 'Concha de vainilla 6, Sucursal Centro');
    await press(page, 'Traspasar existencias');
    const branch = dialog.getByLabel('Sucursal de destino');
    await branch.selectOption({ label: 'Sucursal Altabrisa' });
    await dialog.getByLabel('Cantidad').fill('20');
    await press(dialog, 'Revisar operación');
    await press(confirmation(page), 'Traspasar existencias');
    await text(dialog, 'Esta sucursal aún no tiene inventario del producto.');
    assert.equal(await marked(branch), true);
    assert.equal(await dialog.getByLabel('Cantidad').inputValue(), '20');
    await branch.selectOption({ label: 'Sucursal Norte' });
    await press(dialog, 'Revisar operación');
    await text(confirmation(page), 'se agregarán a Sucursal Norte');
    await press(confirmation(page), 'Traspasar existencias');
    await dialog.waitFor({ state: 'hidden' });
    await text(page, 'Salida por traspaso');
    await text(page, 'Inventario de destino #23');
    assert.equal(inventory.rows[5].cantidad, 4);
  });

  test('Los errores 422 llegan a su campo y el reintento conserva la clave', async (t) => {
    const answers = [
      {
        status: 422,
        json: { detail: [{ type: 'x', loc: ['body', 'salida', 'cantidad'], msg: 'bad input' }] },
      },
      'abort',
    ];
    const { page, dialog, calls } = await start(t, {
      api: ({ path, method }) =>
        method === 'POST' && path.includes('operativo') ? answers.shift() : undefined,
    });
    await see(page, 'Concha de vainilla 6, Sucursal Centro');
    await press(page, 'Registrar salida');
    await dialog.getByLabel('Cantidad').fill('5');
    const send = async () => {
      await press(dialog, 'Revisar operación');
      await press(confirmation(page), 'Registrar salida');
    };
    await send();
    await text(dialog, 'El servidor no aceptó la cantidad.');
    assert.equal(await dialog.getByText('bad input').count(), 0);
    await send();
    await dialog.locator('.catalog-notice').waitFor();
    await send();
    await dialog.waitFor({ state: 'hidden' });
    const keys = new Set(writes(calls).map((call) => call.headers['idempotency-key']));
    assert.equal(writes(calls).length, 3);
    assert.equal(keys.size, 1);
  });

  test('Un resultado incierto bloquea el reenvío y vuelve a consultar al cerrar', async (t) => {
    const { page, dialog, calls } = await start(t, {
      api: ({ method }) => (method === 'PATCH' ? { status: 503, json: {} } : undefined),
    });
    await see(page, 'Concha de vainilla, Sucursal Centro');
    await press(page, 'Modificar mínimo');
    await dialog.getByLabel('Stock mínimo').fill('9');
    await press(dialog, 'Revisar cambio');
    await press(confirmation(page), 'Modificar mínimo');
    await text(dialog, 'No se pudo comprobar el resultado');
    assert.equal(await dialog.locator('[type=submit]').count(), 0);
    assert.equal(writes(calls).length, 1);
    const reads = () => calls.filter((call) => call.path === '/inventarios/2').length;
    const earlier = reads();
    await dialog.locator('[dgActions]').getByRole('button', { name: 'Cerrar' }).click();
    await dialog.waitFor({ state: 'hidden' });
    await page.locator('.inv-stats').waitFor();
    assert.equal(reads(), earlier + 1);
  });

  test('Detalle e historial: esqueleto, error, reintento y páginas', async (t) => {
    let failing = true;
    const { page } = await start(t, {
      api: async ({ path }) => {
        if (!path.startsWith('/inventarios/1')) return;
        await new Promise((resolve) => setTimeout(resolve, 250));
        if (failing) return { status: 500, json: {} };
      },
    });
    await press(page, 'Ver inventario de Pastel de tres leches con fresas, Sucursal Centro');
    await page.locator('dg-skeleton .dg-loading').first().waitFor();
    const retry = page.getByRole('button', { name: 'Reintentar' });
    await retry.waitFor();
    failing = false;
    await retry.click();
    await page.locator('.inv-stats').waitFor();
    await text(page, 'Pedido #101');
    await press(page, 'Siguiente →');
    await text(page, 'Página 2');
    await press(page, '← Volver a inventario');
    await text(page, '1–15 de 34');
  });

  for (const theme of ['light', 'dark', 'cocoa', 'burgundy'])
    test(`Accesible y sin desbordamiento de 320 a 1440 px: ${theme}`, async (t) => {
      const { page, dialog } = await start(t, { theme });
      const audit = async (view) => {
        for (const width of [320, 390, 768, 1024, 1440]) {
          await page.setViewportSize({ width, height: 900 });
          await page.waitForTimeout(150);
          const wide = await page.evaluate(() =>
            [
              document.documentElement,
              ...document.querySelectorAll('.list-table, .dg-modal .dg-body, .inv-results ul'),
            ]
              .map((box) => box.scrollWidth - box.clientWidth)
              .filter((extra) => extra > 1),
          );
          assert.deepEqual(wide, [], `${view} ${width}: desbordamiento`);
          if (width === 320 || width === 1440)
            assert.deepEqual(await axe(page), [], `${view} ${width}`);
        }
      };
      await text(page, '1–15 de 34');
      await audit('listado');
      await press(page, 'Crear inventario');
      await dialog.getByLabel('Sucursal').selectOption({ label: 'Sucursal Altabrisa' });
      await product(dialog).fill('concha');
      await option(dialog, 'Concha de vainilla 6').waitFor();
      await audit('crear');
      await press(dialog, 'Cancelar');
      await dialog.waitFor({ state: 'hidden' });
      await see(page, 'Pastel de tres leches con fresas, Sucursal Centro');
      await text(page, 'Página 1');
      await audit('detalle');
      await press(page, 'Registrar salida');
      await dialog.getByLabel('Cantidad').fill('99');
      await text(dialog, 'Reduce la cantidad.');
      await audit('salida');
      await dialog.getByLabel('Cantidad').fill('20');
      await press(dialog, 'Revisar operación');
      await text(confirmation(page), 'Se retirarán 20 unidades');
      await audit('confirmación');
    });
});
