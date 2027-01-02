import { describe, test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';
import { frontendServer } from './server.mjs';
import { createCatalog, openAdmin } from './catalog-fixture.mjs';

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

async function start(t, module, { context, ...options } = {}) {
  const session = await browser.newContext({
    viewport: { width: 1280, height: 900 },
    reducedMotion: 'reduce',
    ...context,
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
    ...(await openAdmin(page, server.url, module, options)),
  };
}
const text = (scope, value) => scope.getByText(value).first().waitFor();
const press = (scope, name) => scope.getByRole('button', { name, exact: true }).click();
const confirm = (page, name) =>
  page.locator('dialog[open]:not(.dg-modal)').getByRole('button', { name, exact: true }).click();
const sent = (calls, method, path) =>
  calls.filter((call) => call.method === method && call.path === path);
const invalid = (scope, label) =>
  scope.getByLabel(label).evaluate((element) => element.getAttribute('aria-invalid') === 'true');
const photo = 'public/images/atelier.webp';

async function axe(page) {
  await page.addScriptTag({ path: 'node_modules/axe-core/axe.min.js' });
  return page.evaluate(async () =>
    (
      await window.axe.run(document, { runOnly: ['wcag2a', 'wcag2aa', 'wcag21aa'] })
    ).violations.flatMap((v) => v.nodes.map((n) => [v.id, n.target, n.failureSummary])),
  );
}

describe('Catálogos e identidad', { concurrency: 4 }, () => {
  test('Productos filtra, busca y pagina con los mismos parámetros', async (t) => {
    const { page, calls } = await start(t, 'products');
    await text(page, '1–20 de 25');
    await press(page, 'Siguiente →');
    await text(page, '21–25 de 25');
    assert.equal(sent(calls, 'GET', '/productos').at(-1).query.offset, '20');
    await page.getByLabel('Categoría del producto').selectOption({ label: 'Galletas' });
    await text(page, /^1–6 de 6$/);
    assert.equal(sent(calls, 'GET', '/productos').at(-1).query.categoria_id, '3');
    await page.getByPlaceholder('Buscar en productos').fill('inexistente');
    await text(page, 'Sin resultados en productos');
    await press(page, 'Limpiar');
    await text(page, '1–20 de 25');
  });

  test('Editar producto explica el precio y envía solo lo modificado', async (t) => {
    const { page, dialog, calls, catalog } = await start(t, 'products');
    await press(page, 'Editar Concha de vainilla');
    const price = dialog.getByLabel(/^Precio/);
    for (const [value, message] of [
      ['1,200', 'Quita las comas'],
      ['$20', 'Escribe solo números'],
      ['-5', 'no puede ser negativo'],
      ['12.345', 'máximo dos decimales'],
      ['', 'Ingresa el precio.'],
    ]) {
      await price.fill(value);
      await price.blur();
      await text(dialog, message);
    }
    await price.fill('21.50');
    await press(dialog, 'Guardar cambios');
    await confirm(page, 'Guardar cambios');
    await dialog.waitFor({ state: 'hidden' });
    assert.deepEqual(sent(calls, 'PATCH', '/productos/2')[0].body, { precio: '21.50' });
    assert.equal(catalog.lists.productos[1].precio, '21.50');
  });

  test('El rechazo del servidor marca su campo y conserva lo escrito', async (t) => {
    const { page, dialog, calls } = await start(t, 'categories');
    await press(page, 'Nueva categoría');
    await press(dialog, 'Crear categoría');
    await text(dialog, 'Ingresa el nombre.');
    assert.equal(sent(calls, 'POST', '/categorias').length, 0);
    await dialog.getByLabel('Nombre').fill('Pasteles');
    await dialog.getByLabel('Descripción').fill('Texto que debe conservarse');
    await press(dialog, 'Crear categoría');
    await text(dialog, 'Ya existe una categoría con este nombre. Escribe otro.');
    assert.equal(await invalid(dialog, 'Nombre'), true);
    assert.equal(await dialog.getByLabel('Descripción').inputValue(), 'Texto que debe conservarse');
    await dialog.getByLabel('Nombre').fill('Bocadillos');
    await press(dialog, 'Crear categoría');
    await dialog.waitFor({ state: 'hidden' });
    await text(page, 'Bocadillos');
  });

  test('Los errores 422 se asignan a cada campo sin texto técnico', async (t) => {
    const { page, dialog } = await start(t, 'customers', {
      api: ({ path, method }) =>
        path === '/clientes' && method === 'POST'
          ? {
              status: 422,
              json: {
                detail: [
                  { type: 'value_error', loc: ['body', 'email'], msg: 'value is not valid' },
                ],
              },
            }
          : undefined,
    });
    await press(page, 'Nuevo cliente');
    await dialog.getByLabel('Nombre').fill('Ana');
    await dialog.getByLabel('Correo electrónico').fill('ana@example.test');
    await press(dialog, 'Crear cliente');
    await text(dialog, 'El servidor no aceptó el correo electrónico. Revisa su formato.');
    assert.equal(await invalid(dialog, 'Correo electrónico'), true);
    assert.equal(await dialog.getByText('value is not valid').count(), 0);
    assert.equal(await dialog.getByLabel('Nombre').inputValue(), 'Ana');
  });

  test('Clientes valida sus datos y asocia la cuenta repetida a su campo', async (t) => {
    const { page, dialog, calls } = await start(t, 'customers');
    await press(page, 'Nuevo cliente');
    for (const [label, value, message] of [
      ['Nombre', '   ', 'No uses solo espacios'],
      ['Correo electrónico', 'ana', 'Falta la arroba'],
      ['Correo electrónico', 'ana@correo', 'El dominio está incompleto'],
      ['Teléfono', '9991234x', 'Quita «x»'],
      ['Fecha de nacimiento', '2999-01-01', 'no puede ser posterior a hoy'],
      ['ID de cuenta de usuario', 'abc', 'solo números enteros'],
    ]) {
      await dialog.getByLabel(label).fill(value);
      await dialog.getByLabel(label).blur();
      await text(dialog, message);
    }
    await dialog.getByLabel('Nombre').fill('Ana');
    await dialog.getByLabel('Correo electrónico').fill('ana@example.org');
    await dialog.getByLabel('Teléfono').fill('');
    await dialog.getByLabel('Fecha de nacimiento').fill('');
    await dialog.getByLabel('ID de cuenta de usuario').fill('7');
    await press(dialog, 'Crear cliente');
    await text(dialog, 'Esta cuenta ya pertenece a otro cliente.');
    await dialog.getByLabel('ID de cuenta de usuario').fill('8');
    await press(dialog, 'Crear cliente');
    await dialog.waitFor({ state: 'hidden' });
    assert.deepEqual(sent(calls, 'POST', '/clientes').at(-1).body, {
      nombre: 'Ana',
      email: 'ana@example.org',
      usuario_id: 8,
    });
    await press(page, 'María');
    await text(dialog, 'maria@example.org');
  });

  test('La confirmación informa por qué no se desactiva una categoría', async (t) => {
    const { page, catalog } = await start(t, 'categories');
    await press(page, 'Desactivar Pasteles');
    await confirm(page, 'Desactivar');
    await text(page.locator('dialog[open]'), 'tiene productos activos asociados');
    assert.equal(catalog.lists.categorias[0].activo, true);
  });

  test('El detalle muestra el esqueleto, el error y permite reintentar', async (t) => {
    let failing = true;
    const { page, dialog } = await start(t, 'categories', {
      api: async ({ path }) => {
        if (path !== '/categorias/1') return;
        await new Promise((resolve) => setTimeout(resolve, 300));
        if (failing) return { status: 500, json: {} };
      },
    });
    await press(page, 'Pasteles');
    await dialog.locator('dg-skeleton').waitFor();
    await dialog.getByRole('button', { name: 'Reintentar' }).waitFor();
    failing = false;
    await dialog.getByRole('button', { name: 'Reintentar' }).click();
    await text(dialog, 'Pasteles enteros para celebraciones');
  });

  test('Fotografía: vista previa, guardado, reemplazo y retiro', async (t) => {
    const { page, dialog, calls } = await start(t, 'products');
    await press(page, 'Concha de vainilla');
    const input = dialog.locator('input[type=file]');
    await input.setInputFiles({
      name: 'nota.txt',
      mimeType: 'text/plain',
      buffer: Buffer.from('x'),
    });
    await text(dialog, 'El archivo no es JPG, PNG ni WebP.');
    await input.setInputFiles(photo);
    await dialog.getByAltText('Vista previa de la fotografía').waitFor();
    await press(dialog, 'Quitar selección');
    await dialog.getByAltText('Vista previa de la fotografía').waitFor({ state: 'hidden' });
    await input.setInputFiles(photo);
    await press(dialog, 'Guardar fotografía');
    await dialog.getByAltText('Fotografía actual del producto').waitFor();
    assert.equal(sent(calls, 'PUT', '/administracion/productos/2/imagen').length, 1);
    await input.setInputFiles(photo);
    await press(dialog, 'Guardar fotografía');
    await dialog.getByAltText('Vista previa de la fotografía').waitFor({ state: 'hidden' });
    assert.equal(sent(calls, 'PUT', '/administracion/productos/2/imagen').length, 2);
    await press(dialog, 'Retirar fotografía');
    await confirm(page, 'Retirar');
    await dialog.getByAltText('Fotografía actual del producto').waitFor({ state: 'hidden' });
    assert.equal(calls.filter((call) => call.method === 'DELETE').length, 1);
  });

  test('Nuevo producto conserva los datos tras un rechazo y se crea con inventario', async (t) => {
    let failing = true;
    const { page, calls } = await start(t, 'products', {
      api: ({ path }) =>
        failing && path === '/administracion/productos'
          ? { status: 422, json: { detail: 'Categoría no disponible' } }
          : undefined,
    });
    await press(page, 'Nuevo producto');
    const form = page.locator('#product-form');
    await press(form, 'Guardar producto');
    await text(form, 'Ingresa el nombre del producto.');
    await text(form, 'Selecciona una sucursal.');
    await form.getByLabel('Nombre').fill('Tarta de queso');
    await form.getByLabel('Categoría').selectOption({ label: 'Pasteles' });
    await form.getByLabel('Precio (MXN)').fill('220.00');
    await press(form, 'Agregar sucursal');
    const branches = form.getByLabel('Sucursal', { exact: false }).and(form.locator('select'));
    await branches.nth(0).selectOption({ index: 1 });
    const chosen = await branches.nth(0).inputValue();
    assert.equal(
      await branches.nth(1).locator(`option[value="${chosen}"]`).isDisabled(),
      true,
      'una sucursal elegida no se repite',
    );
    await branches.nth(1).selectOption({ index: 2 });
    await form.getByLabel('Existencias iniciales').nth(0).fill('12');
    await press(form, 'Guardar producto');
    await form.locator('[dgControl][aria-invalid=true]').waitFor();
    assert.equal(await invalid(form, 'Categoría'), true);
    assert.equal(await form.getByLabel('Nombre').inputValue(), 'Tarta de queso');
    assert.equal(await form.getByLabel('Existencias iniciales').nth(0).inputValue(), '12');
    failing = false;
    await press(form, 'Guardar producto');
    await text(page, 'SKU asignado');
    const { body } = sent(calls, 'POST', '/administracion/productos').at(-1);
    assert.equal(body.inventarios.length, 2);
    assert.equal(body.inventarios[0].existencias_iniciales, 12);
  });

  test('Identidad actualiza la vista previa, valida y guarda', async (t) => {
    const catalog = createCatalog();
    const { page, calls } = await start(t, 'identity', { catalog });
    const form = page.locator('#identity-form');
    const card = page.locator('.brand-card');
    await form.getByLabel('Nombre comercial').fill('La Espiga');
    await text(card, 'La Espiga');
    const color = form.getByRole('textbox', { name: 'Color institucional', exact: true });
    await color.fill('azul');
    await color.blur();
    await text(form, 'Usa # y seis dígitos');
    await color.fill('#204060');
    assert.equal(
      await card.locator('header').evaluate((e) => e.style.backgroundColor),
      'rgb(32, 64, 96)',
    );
    await form.getByLabel('URL del logotipo').fill('logo.png');
    await form.getByLabel('URL del logotipo').blur();
    await form.locator('[aria-invalid=true]').first().waitFor();
    await form.getByLabel('URL del logotipo').fill('');
    await press(form, 'Guardar identidad');
    await confirm(page, 'Guardar identidad');
    await page.locator('.toast.success').waitFor();
    const { body } = sent(calls, 'PUT', '/administracion/identidad')[0];
    assert.equal(body.nombre, 'La Espiga');
    assert.equal(body.color, '#204060');
  });

  for (const theme of ['light', 'dark', 'cocoa', 'burgundy'])
    test(`Accesible y sin desbordamiento de 320 a 1440 px: ${theme}`, async (t) => {
      const { page, dialog } = await start(t, 'products', { theme });
      const go = async (module) => {
        await page
          .locator(`a[href="/admin/${module}"]`)
          .first()
          .evaluate((element) => element.click());
        await page.waitForURL('**/admin/' + module);
      };
      const audit = async (view) => {
        for (const width of [320, 390, 768, 1024, 1440]) {
          await page.setViewportSize({ width, height: 900 });
          await page.waitForTimeout(120);
          const wide = await page.evaluate(() => {
            const limit = document.documentElement.clientWidth;
            const boxes = [...document.querySelectorAll('.list-table, .dg-modal .dg-body')];
            return [
              document.documentElement.scrollWidth - limit,
              ...boxes.map((box) => box.scrollWidth - box.clientWidth),
            ].filter((extra) => extra > 1);
          });
          assert.deepEqual(wide, [], `${view} ${width}: desbordamiento`);
          if (width === 320 || width === 1440)
            assert.deepEqual(await axe(page), [], `${view} ${width}`);
        }
      };
      await text(page, '1–20 de 25');
      await audit('productos');
      await press(page, 'Pastel de tres leches con fresas');
      await dialog.locator('.catalog-data').first().waitFor();
      await audit('detalle');
      await press(dialog, 'Editar producto');
      await dialog.getByLabel(/^Precio/).fill('1,2');
      await text(dialog, 'Quita las comas');
      await audit('editar');
      await press(dialog, 'Cancelar');
      await dialog.waitFor({ state: 'hidden' });
      await press(page, 'Nuevo producto');
      await press(page, 'Agregar sucursal');
      await press(page, 'Guardar producto');
      await text(page, 'Ingresa el nombre del producto.');
      await audit('nuevo producto');
      await go('customers');
      await text(page, 'Guadalupe Concepción');
      await audit('clientes');
      await press(page, 'Nuevo cliente');
      await dialog.getByLabel('Nombre').waitFor();
      await audit('nuevo cliente');
      await press(dialog, 'Cancelar');
      await dialog.waitFor({ state: 'hidden' });
      await go('identity');
      await page.locator('.brand-card').waitFor();
      await audit('identidad');
    });
});
