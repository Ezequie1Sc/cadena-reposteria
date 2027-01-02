import { describe, test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';
import { frontendServer } from './server.mjs';
import { openBranches, savedBranch } from './branch-fixture.mjs';

let browser, server;
before(async () => {
  server = await frontendServer();
  browser = await chromium.launch({
    ...(process.env.CHROME_PATH
      ? { executablePath: process.env.CHROME_PATH }
      : { channel: 'chrome' }),
    args: ['--enable-unsafe-swiftshader'],
  });
});
after(async () => {
  await browser?.close();
  await server?.close();
});

const box = (a, b, c, d) => [
  [
    [a, b],
    [c, b],
    [c, d],
    [a, d],
    [a, b],
  ],
];
const style = {
  version: 8,
  sources: {
    land: {
      type: 'geojson',
      data: {
        type: 'Feature',
        properties: {},
        geometry: { type: 'Polygon', coordinates: box(-120, 20.967, -89.624, 40) },
      },
    },
  },
  layers: [
    { id: 'background', type: 'background', paint: { 'background-color': '#fff' } },
    { id: 'water', type: 'fill', source: 'land', paint: { 'fill-color': '#00f' } },
  ],
};
const feature = (properties, lng = -89.6195, lat = 20.9755) => ({
  type: 'Feature',
  properties: { city: 'Mérida', state: 'Yucatán', country: 'México', ...properties },
  geometry: { type: 'Point', coordinates: [lng, lat] },
});
const house = feature({
  type: 'house',
  street: 'Paseo de Montejo',
  housenumber: '485',
  district: 'Centro',
  postcode: '97000',
});

async function start(t, options = {}) {
  const context = await browser.newContext({
    viewport: { width: 1280, height: 900 },
    reducedMotion: 'reduce',
    ...options.context,
  });
  const page = await context.newPage();
  page.setDefaultTimeout(8000);
  const errors = [],
    geo = [];
  page.on('pageerror', (error) => errors.push(error.message));
  t.after(async () => {
    await context.close();
    assert.deepEqual(errors, []);
  });
  await page.route('https://tiles.openfreemap.org/**', async (route) =>
    (await options.tiles?.(route)) ? undefined : route.fulfill({ json: style }),
  );
  await page.route('https://photon.komoot.io/**', async (route) => {
    const url = new URL(route.request().url());
    geo.push(url);
    const custom = await options.places?.(url, route);
    if (custom === true) return;
    await route.fulfill({ json: { features: custom ?? [house] } });
  });
  if (options.script) await page.addInitScript(options.script);
  const calls = await openBranches(page, server.url, options);
  return { page, calls, geo };
}
const field = (page, name) => page.locator(`#branch-form [formcontrolname="${name}"]`);
const value = (page, name) => field(page, name).inputValue();
const state = (page, name, expected) =>
  page.locator(`dg-field[data-state="${expected}"] [formcontrolname="${name}"]`).waitFor();
const ready = (page) => page.locator('.cover').waitFor({ state: 'detached' });
const writes = (calls) =>
  calls.filter((c) => c.path.startsWith('/sucursales') && c.method !== 'GET');
async function create(page) {
  await page.getByRole('button', { name: 'Nueva sucursal' }).click();
  await page.locator('.canvas canvas').waitFor();
  await ready(page);
}
async function edit(page) {
  await page.getByRole('button', { name: 'Editar Sucursal Centro' }).click();
  await page.locator('.branch-pin').waitFor();
  await ready(page);
}
const submit = (page) => page.locator('[dgActions] [type=submit]').click();
async function find(page, text = 'Montejo 485') {
  await page.locator('.search input').fill(text);
  await page.locator('.results li').first().waitFor();
}
const until = async (check, message) => {
  for (let i = 0; i < 80; i++) {
    if (await check()) return;
    await new Promise((resolve) => setTimeout(resolve, 50));
  }
  assert.fail(message);
};

describe('Formulario de sucursal', { concurrency: 4 }, () => {
  test('Alta: errores por campo, búsqueda, autocompletado y un único POST', async (t) => {
    const { page, calls } = await start(t);
    await create(page);
    assert.equal(await page.locator('dialog.dg-modal').evaluate((d) => d.offsetWidth), 920);
    assert.equal(await field(page, 'latitud').count(), 0);
    assert.equal(await page.locator('[aria-invalid=true]').count(), 0);
    await submit(page);
    for (const text of [
      /Ingresa el nombre/,
      /Ingresa el código/,
      /calle y el número/,
      /Ingresa la ciudad/,
    ])
      await page.getByText(text).waitFor();
    assert.ok(await field(page, 'nombre').evaluate((e) => e === document.activeElement));
    assert.equal(writes(calls).length, 0);

    await field(page, 'nombre').fill('  Montejo ');
    await state(page, 'nombre', 'valid');
    await field(page, 'codigo').fill('MON-02');
    await find(page);
    await page.keyboard.press('Enter');
    await page.getByText('Ubicación seleccionada').waitFor();
    assert.equal(await value(page, 'direccion'), 'Paseo de Montejo 485, Centro');
    assert.equal(await value(page, 'codigo_postal'), '97000');
    await state(page, 'ciudad', 'valid');
    assert.equal(writes(calls).length, 0);
    await submit(page);
    await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
    await page.getByText('Registro creado').waitFor();
    assert.deepEqual(writes(calls), [
      {
        path: '/sucursales',
        method: 'POST',
        body: {
          nombre: 'Montejo',
          codigo: 'MON-02',
          direccion: 'Paseo de Montejo 485, Centro',
          ciudad: 'Mérida',
          estado: 'Yucatán',
          codigo_postal: '97000',
          latitud: '20.9755000',
          longitud: '-89.6195000',
        },
      },
    ]);
  });

  test('Alta sin mapa: las coordenadas siguen siendo opcionales y se omiten', async (t) => {
    const { page, calls } = await start(t, { geocoding: false });
    await create(page);
    assert.equal(await page.locator('.search').count(), 0);
    for (const [key, text] of Object.entries({
      nombre: 'Norte',
      codigo: 'N-1',
      direccion: 'Calle 1',
      ciudad: 'Mérida',
      estado: 'Yucatán',
    }))
      await field(page, key).fill(text);
    await submit(page);
    await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
    const [{ body }] = writes(calls);
    assert.deepEqual(Object.keys(body), ['nombre', 'codigo', 'direccion', 'ciudad', 'estado']);
  });

  test('Edición: marcador recuperado, confirmación y PATCH solo con cambios', async (t) => {
    const { page, calls, geo } = await start(t);
    await edit(page);
    await page.getByText('Ubicación guardada').waitFor();
    assert.equal(await value(page, 'direccion'), savedBranch.direccion);
    assert.equal(geo.length, 0);
    await submit(page);
    await page.getByText('Modifica al menos un campo para guardar.').waitFor();
    await field(page, 'telefono').fill('');
    await field(page, 'nombre').fill('Centro Histórico');
    await submit(page);
    await page.getByRole('button', { name: 'Cancelar' }).last().click();
    await until(() => page.locator('[dgActions] [type=submit]').isEnabled());
    assert.equal(writes(calls).length, 0);
    assert.equal(await value(page, 'nombre'), 'Centro Histórico');
    await submit(page);
    await page.locator('#confirm-title').waitFor();
    await page.locator('app-confirm-dialog .btn-primary').click();
    await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
    assert.deepEqual(writes(calls), [
      {
        path: '/sucursales/1',
        method: 'PATCH',
        body: { nombre: 'Centro Histórico', telefono: null },
      },
    ]);
  });

  test('Edición: mover no pisa la dirección guardada, sugerir, restaurar y quitar', async (t) => {
    const neighbor = structuredClone(house);
    neighbor.geometry.coordinates = [-89.6225, 20.9671];
    const { page, calls } = await start(t, { places: () => [neighbor] });
    await edit(page);
    const pin = page.locator('.branch-pin');
    const from = await pin.boundingBox();
    await page.mouse.move(from.x + 20, from.y + 20);
    await page.mouse.down();
    await page.mouse.move(from.x + 80, from.y + 50, { steps: 5 });
    await page.mouse.up();
    await page.getByText('Conservamos la dirección que ya tenías.').waitFor();
    assert.equal(await value(page, 'direccion'), savedBranch.direccion);
    await page.getByRole('button', { name: 'Usar la del mapa' }).click();
    // El número vecino está lejos del punto, así que no se copia.
    assert.equal(await value(page, 'direccion'), 'Paseo de Montejo, Centro');
    await page.getByRole('button', { name: 'Restaurar' }).click();
    await page.getByText('Ubicación guardada').waitFor();
    await until(async () => Math.abs((await pin.boundingBox()).x - from.x) < 3, 'restaurar');
    await page.getByRole('button', { name: 'Quitar' }).click();
    assert.equal(await pin.count(), 0);
    await submit(page);
    await page.locator('app-confirm-dialog .btn-primary').click();
    await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
    assert.deepEqual(writes(calls)[0].body, {
      direccion: 'Paseo de Montejo, Centro',
      latitud: null,
      longitud: null,
    });
  });

  test('Marcador con teclado y toque en el mapa, con una sola consulta de dirección', async (t) => {
    const { page, geo } = await start(t, {
      places: () => [feature({ type: 'street', name: 'Calle 61' }, -89.6237, 20.9674)],
    });
    await edit(page);
    const pin = page.locator('.branch-pin');
    const before = await pin.boundingBox();
    await pin.focus();
    for (let i = 0; i < 4; i++) await page.keyboard.press('ArrowRight');
    assert.ok((await pin.boundingBox()).x > before.x + 18);
    await until(() => geo.length === 1, 'sin consulta');
    await page.waitForTimeout(900);
    assert.equal(geo.length, 1);
    const map = await page.locator('.canvas').boundingBox();
    await page.mouse.click(map.x + 600, map.y + 200);
    await until(async () => Math.abs((await pin.boundingBox()).x + 20 - (map.x + 600)) < 4, 'pin');
  });

  test('Una corrección manual sobrevive a otra búsqueda y lo automático se actualiza', async (t) => {
    const other = feature({
      type: 'house',
      street: 'Calle 20',
      housenumber: '8',
      city: 'Progreso',
    });
    const { page } = await start(t, {
      places: (url) => (url.searchParams.get('q')?.includes('20') ? [other] : [house]),
    });
    await create(page);
    await find(page);
    await page.locator('.results li').first().click();
    await field(page, 'direccion').fill('Montejo 485, local 3');
    await find(page, 'Calle 20');
    await page.locator('.results li').first().click();
    assert.equal(await value(page, 'direccion'), 'Montejo 485, local 3');
    assert.equal(await value(page, 'ciudad'), 'Progreso');
    // El nuevo lugar no informa código postal: el anterior se retira y no se inventa otro.
    assert.equal(await value(page, 'codigo_postal'), '');
    await page.getByText('Conservamos la dirección que ya tenías.').waitFor();
  });

  test('Una ciudad solo centra el mapa. No coloca el marcador', async (t) => {
    const { page } = await start(t, {
      places: () => [feature({ type: 'city', name: 'Mérida' })],
    });
    await create(page);
    await page.getByRole('button', { name: 'Marcar el centro' }).click();
    await page.getByText(/Acércate hasta distinguir/).waitFor();
    assert.equal(await page.locator('.branch-pin').count(), 0);
    await find(page, 'Mérida');
    await page.locator('.results li').first().click();
    await page.getByText(/Toca el punto exacto de la sucursal/).waitFor();
    assert.equal(await page.locator('.branch-pin').count(), 0);
    assert.equal(await value(page, 'ciudad'), '');
  });

  test('Ubicación del dispositivo: solo al pulsar, con precisión y confirmación', async (t) => {
    const { page } = await start(t, {
      context: {
        permissions: ['geolocation'],
        geolocation: { latitude: 21.2, longitude: -89.65, accuracy: 1500 },
      },
      script: () => {
        window.asked = 0;
        const original = navigator.geolocation.getCurrentPosition.bind(navigator.geolocation);
        navigator.geolocation.getCurrentPosition = (...args) => (window.asked++, original(...args));
      },
    });
    await create(page);
    assert.equal(await page.evaluate(() => window.asked), 0);
    await page.getByRole('button', { name: 'Usar mi ubicación' }).click();
    await page.getByText(/±1.5 km/).waitFor();
    assert.equal(await page.locator('.branch-pin').count(), 0);
    assert.equal(await value(page, 'direccion'), '');
    await page.getByRole('button', { name: 'No', exact: true }).click();
    await page.getByText('Sin ubicación seleccionada').waitFor();
    await page.getByRole('button', { name: 'Usar mi ubicación' }).click();
    await page.getByRole('button', { name: 'Colocar marcador aquí' }).click();
    await page.locator('.branch-pin:focus').waitFor();
    await page.getByText(/Tu ubicación era aproximada/).waitFor();
  });

  test('Permiso de ubicación denegado', async (t) => {
    const { page } = await start(t, {
      script: () => {
        navigator.geolocation.getCurrentPosition = (_, fail) => fail({ code: 1 });
      },
    });
    await create(page);
    await page.getByRole('button', { name: 'Usar mi ubicación' }).click();
    await page.getByText(/permiso de ubicación está bloqueado/).waitFor();
    await find(page);
  });

  test('Fallos del proveedor: límite, red, sin resultados y reintento', async (t) => {
    let mode = 'limit';
    const { page } = await start(t, {
      places: async (_, route) => {
        if (mode === 'limit') return route.fulfill({ status: 429, json: {} }).then(() => true);
        if (mode === 'down') return route.abort().then(() => true);
        return mode === 'empty' ? [] : [house];
      },
    });
    await edit(page);
    const search = page.locator('.search input');
    await search.fill('Montejo');
    await page.getByText(/demasiadas consultas/).waitFor();
    mode = 'down';
    await page.locator('.results').getByRole('button', { name: 'Reintentar' }).click();
    await page.getByText(/no respondió/).waitFor();
    mode = 'empty';
    await search.fill('zzzz');
    await page.getByText(/Sin resultados\. Prueba/).waitFor();
    await page.keyboard.press('Escape');
    assert.equal(await page.locator('.results').isVisible(), false);
    assert.equal(await page.locator('dialog.dg-modal[open]').count(), 1);
    mode = 'down';
    await page.locator('.branch-pin').focus();
    await page.keyboard.press('ArrowUp');
    await page.getByText(/Escribe la dirección abajo/).waitFor();
    assert.equal(await value(page, 'direccion'), savedBranch.direccion);
  });

  test('Mapa caído: coordenadas manuales validadas y recuperación', async (t) => {
    let down = true;
    const { page } = await start(t, {
      tiles: (route) => down && route.abort().then(() => true),
    });
    await page.getByRole('button', { name: 'Nueva sucursal' }).click();
    await page.getByText(/No se pudo cargar el mapa/).waitFor();
    await field(page, 'latitud').fill('95');
    await page.getByText('La latitud debe estar entre -90 y 90.').waitFor();
    await field(page, 'latitud').fill('20.97');
    await field(page, 'longitud').fill('-89.62');
    await page.getByText('Coordenadas capturadas').waitFor();
    down = false;
    await page.locator('.cover').getByRole('button', { name: 'Reintentar' }).click();
    await page.locator('.branch-pin').waitFor();
    await ready(page);
  });

  test('Errores del servidor: código repetido, campos y ubicación, sin perder datos', async (t) => {
    const answers = [
      { status: 409, json: { detail: 'Ya existe una sucursal con este código' } },
      {
        status: 422,
        json: {
          detail: [
            { loc: ['body', 'telefono'], type: 'string_too_long', msg: 'x' },
            { loc: ['body', 'ciudad'], type: 'string_too_short', msg: 'x' },
          ],
        },
      },
      {
        status: 422,
        json: { detail: [{ loc: ['body', 'latitud'], type: 'less_than_equal', msg: 'x' }] },
      },
      { status: 503, json: { detail: 'No fue posible' } },
    ];
    const { page } = await start(t, {
      api: ({ method, path }) =>
        method === 'PATCH' && path === '/sucursales/1' ? answers.shift() : undefined,
    });
    await edit(page);
    const save = async () => {
      await submit(page);
      await page.locator('app-confirm-dialog .btn-primary').click();
    };
    await field(page, 'codigo').fill('NORTE');
    await save();
    await page
      .locator('#branch-form')
      .getByText('Ya existe una sucursal con este código.')
      .waitFor();
    await until(() => field(page, 'codigo').evaluate((e) => e === document.activeElement), 'foco');
    assert.equal(await value(page, 'codigo'), 'NORTE');
    await field(page, 'codigo').fill('NORTE-2');
    await save();
    await page.getByText('Usa como máximo 20 caracteres.').waitFor();
    await state(page, 'ciudad', 'invalid');
    await until(
      () => field(page, 'telefono').evaluate((e) => e === document.activeElement),
      'foco',
    );
    await field(page, 'telefono').fill('999');
    await field(page, 'ciudad').fill('Mérida');
    await save();
    await page.locator('[data-location-error]:focus').waitFor();
    await page.locator('.branch-pin').focus();
    await page.keyboard.press('ArrowUp');
    await until(async () => !(await page.locator('[data-location-error]').count()), 'persistente');
    await save();
    await page.locator('.branch-notice:focus').waitFor();
    assert.equal(await value(page, 'telefono'), '999');
  });

  test('Carga con skeleton sincronizado, error y reintento', async (t) => {
    let fail = true,
      free;
    const gate = new Promise((resolve) => (free = resolve));
    const { page } = await start(t, {
      context: { reducedMotion: 'no-preference' },
      api: async ({ method, path }) => {
        if (path !== '/sucursales/1' || method !== 'GET') return;
        if (fail) return { status: 503, json: {} };
        await gate;
      },
    });
    await page.getByRole('button', { name: 'Editar Sucursal Centro' }).click();
    const retry = page.locator('.branch-loading').getByRole('button', { name: 'Reintentar' });
    await retry.waitFor();
    fail = false;
    await retry.click();
    await page.locator('.branch-loading .map').waitFor();
    const waves = await page.evaluate(async () => {
      await new Promise((resolve) => setTimeout(resolve, 120));
      return document
        .getAnimations()
        .filter((a) => a.animationName?.includes('dg-sweep'))
        .map((a) => (a.currentTime - a.effect.getTiming().delay) % 1320);
    });
    assert.ok(waves.length > 8);
    assert.ok(waves.every((time) => Math.abs(time - waves[0]) < 20));
    free();
    await page.locator('.branch-pin').waitFor();
  });

  test('El mapa pinta al abrir y libera lienzo, WebGL y nodos en cada cierre', async (t) => {
    const { page } = await start(t, {
      script: () => {
        window.contexts = [];
        const original = HTMLCanvasElement.prototype.getContext;
        HTMLCanvasElement.prototype.getContext = function (type, ...rest) {
          const context = original.call(this, type, ...rest);
          if (/webgl/.test(type) && context && !window.contexts.includes(context))
            window.contexts.push(context);
          return context;
        };
      },
    });
    for (let i = 0; i < 5; i++) {
      await edit(page);
      const canvas = page.locator('.canvas canvas');
      const size = await canvas.boundingBox();
      assert.ok(size.width > 800 && size.height > 250);
      // El estilo de prueba pinta agua y tierra. Un mapa en blanco tendría un solo color.
      const shot = (await page.screenshot({ clip: { ...size } })).toString('base64');
      const colors = await page.evaluate(async (data) => {
        const image = await createImageBitmap(
          await (await fetch('data:image/png;base64,' + data)).blob(),
        );
        const target = new OffscreenCanvas(image.width, image.height).getContext('2d');
        target.drawImage(image, 0, 0);
        const at = (x, y) => [...target.getImageData(x, y, 1, 1).data].join();
        return [at(300, 100), at(700, 290)];
      }, shot);
      assert.notEqual(colors[0], colors[1]);
      await page.keyboard.press('Escape');
      await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
      assert.equal(await page.locator('.maplibregl-map, .branch-pin').count(), 0);
    }
    const lost = await page.evaluate(() => window.contexts.map((c) => c.isContextLost()));
    assert.equal(lost.length, 5);
    assert.ok(lost.every(Boolean));
    await until(() => page.workers().length === 0, 'Quedan procesos del mapa activos');
  });

  test('Cerrar antes de que cargue el mapa no deja recursos', async (t) => {
    const { page } = await start(t, {
      tiles: (route) => new Promise((resolve) => setTimeout(resolve, 600)).then(() => false),
    });
    await page.getByRole('button', { name: 'Nueva sucursal' }).click();
    await page.locator('.cover').waitFor();
    await page.keyboard.press('Escape');
    await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
    await page.waitForTimeout(900);
    assert.equal(await page.locator('.maplibregl-map').count(), 0);
    assert.equal(page.workers().length, 0);
  });

  for (const theme of ['light', 'dark', 'cocoa', 'burgundy'])
    test('Accesibilidad y anchos en tema ' + theme, async (t) => {
      const { page } = await start(t, { theme });
      await create(page);
      await submit(page);
      await find(page);
      await page.addScriptTag({ path: 'node_modules/axe-core/axe.min.js' });
      const audit = async (name) => {
        const found = await page.evaluate(async () =>
          (
            await window.axe.run('dialog.dg-modal', {
              runOnly: ['wcag2a', 'wcag2aa', 'wcag21aa', 'wcag22aa'],
            })
          ).violations.map((v) => [v.id, v.nodes[0].target, v.nodes[0].failureSummary]),
        );
        assert.deepEqual(found, [], name + JSON.stringify(found));
      };
      await audit('búsqueda');
      await page.locator('.results li').first().click();
      await audit('ubicación');
      for (const width of [320, 390, 768, 1024, 1440]) {
        await page.setViewportSize({ width, height: 780 });
        const fit = await page.locator('dialog.dg-modal').evaluate((d) => {
          const body = d.querySelector('.dg-body'),
            foot = d.querySelector('footer').getBoundingClientRect();
          body.scrollTop = 9999;
          const inside = [...d.querySelectorAll('.dg-field, .map, .status, .locate')].every(
            (e) => e.getBoundingClientRect().right <= d.getBoundingClientRect().right,
          );
          return [
            body.scrollWidth <= body.clientWidth,
            foot.bottom <= innerHeight,
            inside,
            d.querySelector('header').getBoundingClientRect().top >= 0,
          ];
        });
        assert.deepEqual(fit, [true, true, true, true], theme + width);
      }
    });
});
