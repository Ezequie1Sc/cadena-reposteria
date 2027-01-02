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
  await page.locator('.pin svg').waitFor();
  await ready(page);
}
const submit = (page) => page.locator('[dgActions] [type=submit]').click();
async function find(page, text = 'Montejo 485') {
  await page.locator('.search input').fill(text);
  await page.locator('.search input').press('Enter');
  await page.locator('.results li').first().waitFor();
}
const confirm = (page) => page.getByRole('button', { name: 'Confirmar ubicación' }).click();
/** Arrastra el mapa. El marcador queda quieto en el centro. */
async function drag(page, x, y) {
  const map = await page.locator('.canvas').boundingBox();
  const from = [map.x + map.width / 2 + 90, map.y + map.height / 2 + 30];
  await page.mouse.move(...from);
  await page.mouse.down();
  await page.mouse.move(from[0] + x, from[1] + y, { steps: 6 });
  await page.mouse.up();
}
const codes = (calls) => writes(calls).map((c) => c.body.codigo);
const until = async (check, message) => {
  for (let i = 0; i < 80; i++) {
    if (await check()) return;
    await new Promise((resolve) => setTimeout(resolve, 50));
  }
  assert.fail(typeof message === 'function' ? message() : message);
};

describe('Formulario de sucursal', { concurrency: 4 }, () => {
  test('Alta: errores por campo, búsqueda, autocompletado y un único POST', async (t) => {
    const { page, calls } = await start(t);
    await create(page);
    assert.equal(await page.locator('dialog.dg-modal').evaluate((d) => d.offsetWidth), 920);
    for (const hidden of ['latitud', 'longitud', 'codigo'])
      assert.equal(await field(page, hidden).count(), 0);
    assert.equal(
      await page
        .locator('dialog.dg-modal')
        .getByText(/código(?! postal)|SUC-/i)
        .count(),
      0,
    );
    assert.equal(await page.locator('[aria-invalid=true]').count(), 0);
    await submit(page);
    for (const text of [/Ingresa el nombre/, /calle y el número/, /Ingresa la ciudad/])
      await page.getByText(text).waitFor();
    assert.ok(await field(page, 'nombre').evaluate((e) => e === document.activeElement));
    assert.equal(writes(calls).length, 0);

    await field(page, 'nombre').fill('  Montejo ');
    await state(page, 'nombre', 'valid');
    await find(page);
    await page.keyboard.press('Enter');
    await page.getByText('¿Es aquí la sucursal?').waitFor();
    assert.equal(await value(page, 'direccion'), '');
    await confirm(page);
    await page.getByText('Ubicación confirmada').waitFor();
    assert.equal(await value(page, 'direccion'), 'Paseo de Montejo 485, Centro');
    assert.equal(await value(page, 'codigo_postal'), '97000');
    await state(page, 'ciudad', 'valid');
    assert.equal(writes(calls).length, 0);
    await submit(page);
    await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
    await page.getByText('Sucursal registrada').waitFor();
    assert.deepEqual(writes(calls), [
      {
        path: '/sucursales',
        method: 'POST',
        body: {
          nombre: 'Montejo',
          direccion: 'Paseo de Montejo 485, Centro',
          ciudad: 'Mérida',
          estado: 'Yucatán',
          codigo_postal: '97000',
          latitud: '20.9755000',
          longitud: '-89.6195000',
          codigo: 'SUC-001',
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
      direccion: 'Calle 1',
      ciudad: 'Mérida',
      estado: 'Yucatán',
    }))
      await field(page, key).fill(text);
    await submit(page);
    await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
    const [{ body }] = writes(calls);
    assert.deepEqual(Object.keys(body), ['nombre', 'direccion', 'ciudad', 'estado', 'codigo']);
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
    await page.locator('app-confirm-dialog').getByRole('button', { name: 'Cancelar' }).click();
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
    await drag(page, 80, 30);
    await page.getByText('¿Es aquí la sucursal?').waitFor();
    await confirm(page);
    await page.getByText('Conservamos la dirección que ya tenías.').waitFor();
    assert.equal(await value(page, 'direccion'), savedBranch.direccion);
    await page.getByRole('button', { name: 'Usar la del mapa' }).click();
    // El número vecino está lejos del punto, así que no se copia.
    assert.equal(await value(page, 'direccion'), 'Paseo de Montejo, Centro');
    await page.getByRole('button', { name: 'Restaurar' }).click();
    await page.getByText('Ubicación guardada').waitFor();
    await page.getByRole('button', { name: 'Quitar' }).click();
    await page.getByText('Sin ubicación seleccionada').waitFor();
    await submit(page);
    await page.locator('app-confirm-dialog .btn-primary').click();
    await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
    assert.deepEqual(writes(calls)[0].body, {
      direccion: 'Paseo de Montejo, Centro',
      latitud: null,
      longitud: null,
    });
  });

  test('Marcador fijo: mover no consulta, confirmar consulta una vez y aviso si falta confirmar', async (t) => {
    const { page, calls, geo } = await start(t, {
      places: () => [feature({ type: 'street', name: 'Calle 61' }, -89.6237, 20.9674)],
    });
    await edit(page);
    const place = () => page.locator('.pin svg').boundingBox();
    const before = await place();
    await page.locator('.canvas canvas').focus();
    for (let i = 0; i < 3; i++) await page.keyboard.press('ArrowRight');
    await page.getByText('¿Es aquí la sucursal?').waitFor();
    await drag(page, -60, 20);
    await page.waitForTimeout(800);
    // Mover el mapa no consulta al proveedor. Solo lo hace confirmar.
    assert.equal(geo.length, 0);
    assert.deepEqual(await place(), before);
    // La ubicación elegida no se pierde en silencio al guardar.
    await submit(page);
    await page.getByText(/Confirma la ubicación del mapa o descártala/).waitFor();
    await until(
      () =>
        page
          .getByRole('button', { name: 'Confirmar ubicación' })
          .evaluate((e) => e === document.activeElement),
      'foco',
    );
    assert.equal(writes(calls).length, 0);
    await page.getByRole('button', { name: 'Descartar' }).click();
    await page.getByText('Ubicación guardada').waitFor();
    await drag(page, 70, 20);
    await confirm(page);
    await until(() => geo.length === 1, 'sin consulta');
    await page.waitForTimeout(400);
    assert.equal(geo.length, 1);
  });

  test('Confirmar antes de recibir la dirección la completa al llegar', async (t) => {
    let free;
    const gate = new Promise((ready) => (free = ready));
    t.after(() => free());
    const { page } = await start(t, {
      places: async (url) => {
        if (url.pathname !== '/reverse') return [house];
        await gate;
        const { lat, lon } = Object.fromEntries(url.searchParams);
        // Sin localidad: se usa el municipio, sin inventar el resto.
        return [
          feature(
            {
              type: 'street',
              name: 'Calle Real',
              city: undefined,
              county: 'Municipio de Campeche',
              state: 'Campeche',
              locality: 'San Román',
            },
            +lon,
            +lat,
          ),
        ];
      },
    });
    await create(page);
    await find(page);
    await page.keyboard.press('Enter');
    await page.getByText('¿Es aquí la sucursal?').waitFor();
    await drag(page, 70, 20);
    await page.getByText('Al confirmar completaremos la dirección.').waitFor();
    await confirm(page);
    await page.getByText('Completando la dirección…').waitFor();
    free();
    await state(page, 'direccion', 'valid');
    assert.equal(await value(page, 'direccion'), 'Calle Real, San Román');
    assert.equal(await value(page, 'ciudad'), 'Campeche');
    assert.equal(await value(page, 'estado'), 'Campeche');
    assert.equal(await value(page, 'codigo_postal'), '');
  });

  test('Dirección de otro estado, sin depender de la ubicación del administrador', async (t) => {
    const remote = feature(
      {
        type: 'house',
        street: 'Avenida Chapultepec',
        housenumber: '120',
        district: 'Americana',
        city: 'Guadalajara',
        state: 'Jalisco',
        postcode: '44160',
      },
      -103.3686,
      20.6737,
    );
    for (const provider of ['photon', 'geoapify']) {
      const asked = [];
      const { page, calls } = await start(t, {
        context: {
          permissions: ['geolocation'],
          geolocation: { latitude: 20.97, longitude: -89.62, accuracy: 12 },
        },
        places: () => [remote],
        ...(provider === 'geoapify' && { geocoding: { provider, key: 'clave-de-prueba' } }),
      });
      await page.route('https://api.geoapify.com/**', (route) => {
        const url = new URL(route.request().url());
        asked.push(url);
        const place = structuredClone(remote);
        place.properties.result_type = 'building';
        return route.fulfill({ json: { type: 'FeatureCollection', features: [place] } });
      });
      page.on('request', (r) => r.url().includes('photon') && asked.push(new URL(r.url())));
      await create(page);
      // Primero consulta su propia posición, en Mérida. La búsqueda no se ve afectada.
      await page.getByRole('button', { name: 'Usar mi ubicación' }).click();
      await page.getByText('¿Es aquí la sucursal?').waitFor();
      await find(page, 'Chapultepec 120 Guadalajara');
      const query = asked.find((url) => /api\/?$|autocomplete/.test(url.pathname)).searchParams;
      for (const bias of ['lat', 'lon', 'bias']) assert.equal(query.get(bias), null);
      await page.keyboard.press('Enter');
      await page
        .getByText(/Avenida Chapultepec 120, Americana, Guadalajara/)
        .last()
        .waitFor();
      await confirm(page);
      await field(page, 'nombre').fill('Chapultepec');
      await submit(page);
      await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
      const [{ body }] = writes(calls);
      assert.deepEqual(body, {
        nombre: 'Chapultepec',
        direccion: 'Avenida Chapultepec 120, Americana',
        ciudad: 'Guadalajara',
        estado: 'Jalisco',
        codigo_postal: '44160',
        latitud: '20.6737000',
        longitud: '-103.3686000',
        codigo: 'SUC-001',
      });
    }
  });

  test('Una corrección manual sobrevive a otra búsqueda y lo automático se actualiza', async (t) => {
    const other = feature(
      {
        type: 'house',
        street: 'Calle 20',
        housenumber: '8',
        city: 'Progreso',
      },
      -89.66,
      21.28,
    );
    const { page } = await start(t, {
      places: (url) => (url.searchParams.get('q')?.includes('20') ? [other] : [house]),
    });
    await create(page);
    await find(page);
    await page.locator('.results li').first().click();
    await confirm(page);
    await field(page, 'direccion').fill('Montejo 485, local 3');
    await find(page, 'Calle 20');
    await page.locator('.results li').first().click();
    await confirm(page);
    assert.equal(await value(page, 'direccion'), 'Montejo 485, local 3');
    assert.equal(await value(page, 'ciudad'), 'Progreso');
    // El nuevo lugar no informa código postal: el anterior se retira y no se inventa otro.
    assert.equal(await value(page, 'codigo_postal'), '');
    await page.getByText('Conservamos la dirección que ya tenías.').waitFor();
  });

  test('Una ciudad solo centra el mapa. No propone una ubicación', async (t) => {
    const { page } = await start(t, {
      places: () => [feature({ type: 'city', name: 'Mérida' })],
    });
    await create(page);
    await find(page, 'Mérida');
    await page.locator('.results li').first().click();
    await page.getByText(/Acércalo hasta la entrada de la sucursal/).waitFor();
    assert.equal(await page.getByRole('button', { name: 'Confirmar ubicación' }).count(), 0);
    assert.equal(await value(page, 'ciudad'), '');
    await page.getByRole('button', { name: 'Acercar mapa' }).click();
    await page.getByText('¿Es aquí la sucursal?').waitFor();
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
    await page.getByText('¿Es aquí la sucursal?').waitFor();
    await page.getByText(/aproximada \(±1.5 km\)/).waitFor();
    assert.equal(await value(page, 'direccion'), '');
    await page.getByRole('button', { name: 'Descartar' }).click();
    await page.getByText('Sin ubicación seleccionada').waitFor();
    await page.getByRole('button', { name: 'Usar mi ubicación' }).click();
    await confirm(page);
    await page.getByText('Ubicación confirmada').waitFor();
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
    const { page, geo } = await start(t, {
      places: async (_, route) => {
        if (mode === 'limit') return route.fulfill({ status: 429, json: {} }).then(() => true);
        if (mode === 'down') return route.abort().then(() => true);
        return mode === 'empty' ? [] : [house];
      },
    });
    await edit(page);
    const search = page.locator('.search input');
    await search.fill('Montejo');
    await page.waitForTimeout(700);
    assert.equal(geo.length, 0, 'Photon no se consulta mientras se escribe');
    await page.getByRole('button', { name: 'Buscar', exact: true }).click();
    await page.getByText(/demasiadas consultas/).waitFor();
    mode = 'down';
    await page.locator('.results').getByRole('button', { name: 'Reintentar' }).click();
    await page.getByText(/no respondió/).waitFor();
    mode = 'empty';
    await search.fill('zzzz');
    await page.keyboard.press('Enter');
    await page.getByText(/Sin resultados\. Prueba/).waitFor();
    await page.keyboard.press('Escape');
    await page.locator('.results').waitFor({ state: 'hidden' });
    assert.equal(await page.locator('dialog.dg-modal[open]').count(), 1);
  });

  test('Mi ubicación con el proveedor caído: conserva el punto, usa la calle y reintenta', async (t) => {
    let mode = 'down';
    const here = { latitude: 21.2, longitude: -89.65 };
    const road = (name, lat) => ({
      type: 'Feature',
      properties: { name },
      geometry: {
        type: 'LineString',
        coordinates: [
          [-89.7, lat],
          [-89.6, lat],
        ],
      },
    });
    const { page, calls, geo } = await start(t, {
      context: { permissions: ['geolocation'], geolocation: { ...here, accuracy: 10 } },
      tiles: (route) =>
        route
          .fulfill({
            json: {
              ...style,
              sources: {
                ...style.sources,
                openmaptiles: {
                  type: 'geojson',
                  data: {
                    type: 'FeatureCollection',
                    features: [
                      road('Calle 25', 21.202),
                      road('Calle 27', 21.2013),
                      road('Calle 27 Norte', 21.2009),
                      road('Calle 23', 21.2001),
                    ],
                  },
                },
              },
              layers: [
                ...style.layers,
                { id: 'road', type: 'line', source: 'openmaptiles', paint: {} },
              ],
            },
          })
          .then(() => true),
      places: async (_, route) => {
        // Así se ve en el navegador un rechazo del proveedor: 403 sin cabeceras CORS o sin conexión.
        if (mode === 'down') return route.abort('timedout').then(() => true);
        return [
          feature(
            {
              type: 'house',
              street: 'Calle 23',
              housenumber: '101',
              city: 'Progreso',
              postcode: '97320',
            },
            here.longitude,
            here.latitude,
          ),
        ];
      },
    });
    await create(page);
    await field(page, 'nombre').fill('Progreso');
    await page.getByRole('button', { name: 'Usar mi ubicación' }).click();
    await confirm(page);
    await page.getByText(/no respondió/).waitFor();
    await page.getByText(/Tomamos la calle del mapa/).waitFor();
    await page.getByText('Ubicación confirmada').waitFor();
    assert.equal(await value(page, 'direccion'), 'Calle 23');
    assert.equal(await value(page, 'ciudad'), '');
    assert.equal(geo.length, 1);
    // En una esquina no se adivina la calle.
    await page.getByRole('button', { name: 'Quitar' }).click();
    await page.context().setGeolocation({ latitude: 21.2011, longitude: -89.65, accuracy: 10 });
    await page.getByRole('button', { name: 'Usar mi ubicación' }).click();
    await confirm(page);
    await page.getByText(/Tu ubicación se conserva/).waitFor();
    assert.equal(await value(page, 'direccion'), '');
    await page.context().setGeolocation({ ...here, accuracy: 10 });
    await page.getByRole('button', { name: 'Usar mi ubicación' }).click();
    await confirm(page);
    await page.getByText(/Tomamos la calle del mapa/).waitFor();
    await field(page, 'codigo_postal').fill('97321');
    mode = 'up';
    await page.locator('.notes').getByRole('button', { name: 'Reintentar' }).click();
    await state(page, 'ciudad', 'valid');
    assert.equal(await value(page, 'direccion'), 'Calle 23 101');
    assert.equal(await value(page, 'codigo_postal'), '97321', 'lo escrito se conserva');
    await submit(page);
    await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
    const [{ body }] = writes(calls);
    assert.equal(body.latitud, '21.2000000');
    assert.equal(body.longitud, '-89.6500000');
  });

  test('Teléfono: México por defecto, límite, pegado, formato y E.164', async (t) => {
    const { page, calls } = await start(t);
    await create(page);
    const phone = field(page, 'telefono');
    const issue = (text) => page.locator('dg-field:has([dgPhone])').getByText(text).waitFor();
    const paste = (text) =>
      phone.evaluate((e, text) => {
        const clipboardData = new DataTransfer();
        clipboardData.setData('text', text);
        const event = new ClipboardEvent('paste', {
          clipboardData,
          bubbles: true,
          cancelable: true,
        });
        e.focus();
        if (e.dispatchEvent(event)) document.execCommand('insertText', false, text);
      }, text);
    const country = page.locator('dg-phone-country .toggle');
    assert.equal(await country.getAttribute('aria-label'), 'País: México, +52');
    assert.ok(
      await country.locator('img').evaluate((e) => e.decode().then(() => e.naturalWidth > 0)),
    );
    await issue('México: 10 dígitos.');
    await phone.pressSequentially('9991234');
    await issue('Faltan 3 dígitos. Un teléfono de México tiene 10 dígitos.');
    await phone.pressSequentially('567899');
    assert.equal(await phone.inputValue(), '999 123 4567');
    await state(page, 'telefono', 'valid');
    // Un dígito de más en medio no desplaza a los demás.
    await page.keyboard.press('Home');
    await page.keyboard.press('5');
    assert.equal(await phone.inputValue(), '999 123 4567');
    // Borrar sobre el espacio borra el dígito anterior.
    for (let i = 0; i < 4; i++) await page.keyboard.press('ArrowRight');
    await page.keyboard.press('Backspace');
    assert.equal(await phone.inputValue(), '991 234 567');
    for (const text of [
      '999 123 4567',
      '+52 999 123 4567',
      '0052 9991234567',
      '+52 1 999 123 4567',
      '52 999 123 4567',
      '044 999 123 4567',
    ]) {
      await phone.fill('');
      await paste(text);
      assert.equal(await phone.inputValue(), '999 123 4567', text);
      await state(page, 'telefono', 'valid');
    }
    // Un pegado con dígitos de más se rechaza entero: recortarlo daría otro número.
    await paste('9991234567890');
    await issue('El número tiene 13 dígitos y en México son 10. Revísalo.');
    assert.equal(await phone.inputValue(), '999 123 4567');
    // Número internacional pegado: cambia el país.
    await paste('+1 (416) 555-0123');
    await page.getByRole('button', { name: 'País: Canadá, +1' }).waitFor();
    await paste('+34 612 34 56 78');
    await page.getByRole('button', { name: 'País: España, +34' }).waitFor();
    for (const [key, text] of Object.entries({
      nombre: 'Norte',
      direccion: 'Calle 1',
      ciudad: 'Mérida',
      estado: 'Yucatán',
    }))
      await field(page, key).fill(text);
    await submit(page);
    await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
    assert.equal(writes(calls)[0].body.telefono, '+34612345678');
  });

  test('Teléfono: buscador de países, teclado y número imposible', async (t) => {
    const { page, calls } = await start(t);
    await create(page);
    const country = page.locator('dg-phone-country .toggle');
    const list = page.getByRole('listbox', { name: 'Países' });
    const query = page.getByLabel('Buscar país o prefijo');
    await country.click();
    assert.match(await list.getByRole('option').first().innerText(), /México/);
    await query.fill('peru');
    await until(async () => (await list.getByRole('option').count()) === 1, 'un solo país');
    assert.match(await list.getByRole('option').innerText(), /Perú/);
    await query.fill('+502');
    await list.getByText('Guatemala').waitFor();
    assert.equal(await list.getByRole('option').count(), 1);
    await query.fill('zzz');
    await page.getByText('Ningún país coincide').waitFor();
    await page.keyboard.press('Escape');
    await list.waitFor({ state: 'detached' });
    assert.equal(await page.locator('dialog.dg-modal[open]').count(), 1);
    await country.click();
    await query.fill('estados unidos');
    await page.keyboard.press('Enter');
    await page.locator('[dgPhone]:focus').waitFor();
    await page.keyboard.type('0123456789');
    await page.getByText(/Este número no existe en Estados Unidos/).waitFor();
    await submit(page);
    assert.equal(writes(calls).length, 0);
  });

  test('Teléfono guardado: se reconoce sin cambiarlo y uno antiguo no bloquea', async (t) => {
    for (const [saved, shown] of [
      ['9991234567', '999 123 4567'],
      ['+13055550123', '(305) 555-0123'],
      ['999 123 ext. 4', '999 123 ext. 4'],
    ]) {
      const { page, calls } = await start(t, {
        api: ({ method, path }) =>
          method === 'GET' && path === '/sucursales/1'
            ? { json: { ...savedBranch, telefono: saved } }
            : undefined,
      });
      await edit(page);
      assert.equal(await value(page, 'telefono'), shown);
      await field(page, 'telefono').focus();
      await field(page, 'nombre').fill('Otra');
      await submit(page);
      await page.locator('app-confirm-dialog .btn-primary').click();
      await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
      assert.deepEqual(writes(calls)[0].body, { nombre: 'Otra' });
    }
  });

  test('Mapa caído: se registra con la dirección escrita y el mapa se recupera', async (t) => {
    let down = true;
    const { page } = await start(t, {
      tiles: (route) => down && route.abort().then(() => true),
    });
    await page.getByRole('button', { name: 'Nueva sucursal' }).click();
    await page.getByText(/No se pudo cargar el mapa/).waitFor();
    assert.equal(await field(page, 'latitud').count(), 0);
    await find(page);
    await page.keyboard.press('Enter');
    await page.getByText('Ubicación confirmada').waitFor();
    assert.equal(await value(page, 'ciudad'), 'Mérida');
    await field(page, 'direccion').fill('Calle 1');
    down = false;
    await page.locator('.cover').getByRole('button', { name: 'Reintentar' }).click();
    await ready(page);
    await page.getByText('Ubicación confirmada').waitFor();
    assert.equal(await value(page, 'direccion'), 'Calle 1');
  });

  test('Código: consecutivo con inactivas, simultáneos, conflicto ajeno y límite', async (t) => {
    const stored = ['CENTRO-01', 'SUC-002', 'suc-009', 'SUC-X'].map((codigo, i) => ({
      ...savedBranch,
      id: i + 1,
      codigo,
      activo: i !== 2,
    }));
    const queries = [];
    let mode = 'rival';
    const { page, calls } = await start(t, {
      api: ({ method, path, route }) => {
        if (path !== '/sucursales') return;
        const query = new URL(route.request().url()).searchParams;
        if (method === 'GET') {
          queries.push(query.get('solo_activos'));
          const rows = stored.filter((b) => b.activo || query.get('solo_activos') === 'false');
          return { json: { sucursales: rows, total: rows.length } };
        }
        const { codigo } = route.request().postDataJSON();
        const clash = (detail) => ({ status: 409, json: { detail } });
        if (mode === 'otro') return clash('Conflicto de datos');
        if (mode === 'siempre') {
          stored.push({ ...savedBranch, id: stored.length + 1, codigo });
          return clash('Ya existe una sucursal con este código');
        }
        // Otra persona gana los dos primeros números: uno antes de validar y otro al guardar.
        if (codigo === 'SUC-010' || codigo === 'SUC-011') {
          stored.push({ ...savedBranch, id: stored.length + 1, codigo });
          return clash(
            codigo === 'SUC-010'
              ? 'Ya existe una sucursal con este código'
              : 'No se pudo crear la sucursal por un conflicto de datos',
          );
        }
        stored.push({ ...savedBranch, id: stored.length + 1, codigo });
        return { status: 201, json: stored.at(-1) };
      },
    });
    const write = async () => {
      await create(page);
      for (const [key, text] of Object.entries({
        nombre: 'Norte',
        direccion: 'Calle 1',
        ciudad: 'Mérida',
        estado: 'Yucatán',
      }))
        await field(page, key).fill(text);
      await submit(page);
    };
    await write();
    await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
    assert.deepEqual(codes(calls), ['SUC-010', 'SUC-011', 'SUC-012']);
    assert.ok(queries.includes('false'));
    // El código aparece en el listado, no durante el registro.
    await page.getByText('SUC-012').first().waitFor();

    mode = 'otro';
    await write();
    await page.locator('.branch-notice').getByText('Conflicto de datos').waitFor();
    assert.deepEqual(codes(calls).slice(3), ['SUC-013']);

    mode = 'siempre';
    await submit(page);
    await page.getByText(/varias sucursales a la vez/).waitFor();
    assert.equal(codes(calls).length, 4 + 5);
    assert.equal(await value(page, 'nombre'), 'Norte');
  });

  test('Respuesta perdida: reintentar no registra la sucursal dos veces', async (t) => {
    const stored = [];
    const { page, calls } = await start(t, {
      api: async ({ method, path, route }) => {
        if (path !== '/sucursales') return;
        if (method === 'GET') return { json: { sucursales: stored, total: stored.length } };
        stored.push({ ...savedBranch, ...route.request().postDataJSON(), id: 9 });
        await route.abort('connectionreset');
        return true;
      },
    });
    await create(page);
    for (const [key, text] of Object.entries({
      nombre: 'Norte',
      direccion: 'Calle 1',
      ciudad: 'Mérida',
      estado: 'Yucatán',
    }))
      await field(page, key).fill(text);
    await submit(page);
    await page.locator('.branch-notice').waitFor();
    await submit(page);
    await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
    assert.deepEqual(codes(calls), ['SUC-001']);
  });

  test('Errores del servidor: campos y ubicación, sin perder datos', async (t) => {
    const answers = [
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
    await field(page, 'nombre').fill('Norte');
    await save();
    await page.getByText('El servidor no admite este teléfono. Revísalo.').waitFor();
    await state(page, 'ciudad', 'invalid');
    await until(
      () => field(page, 'telefono').evaluate((e) => e === document.activeElement),
      'foco',
    );
    await field(page, 'telefono').fill('9991112222');
    await field(page, 'ciudad').fill('Mérida');
    await save();
    await page.locator('[data-location-error]:focus').waitFor();
    await page.locator('.canvas canvas').focus();
    await page.keyboard.press('ArrowUp');
    await confirm(page);
    await until(async () => !(await page.locator('[data-location-error]').count()), 'persistente');
    await save();
    await page.locator('.branch-notice:focus').waitFor();
    assert.equal(await value(page, 'telefono'), '999 111 2222');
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
    await page.locator('.pin svg').waitFor();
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
        return [at(200, 110), at(700, 320)];
      }, shot);
      assert.notEqual(colors[0], colors[1]);
      await page.keyboard.press('Escape');
      await page.locator('dialog.dg-modal').waitFor({ state: 'detached' });
      assert.equal(await page.locator('.maplibregl-map, .pin').count(), 0);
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
      // El formulario lleva el foco al primer error antes de seguir.
      await page.locator('[formcontrolname=nombre]:focus').waitFor();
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
      await page.locator('dg-phone-country .toggle').click();
      await page.getByRole('listbox', { name: 'Países' }).waitFor();
      await page.waitForTimeout(250);
      await audit('países');
      await page.keyboard.press('Escape');
      await page.getByText('¿Es aquí la sucursal?').waitFor();
      await audit('confirmar');
      await confirm(page);
      await audit('ubicación');
      for (const width of [320, 390, 768, 1024, 1440]) {
        await page.setViewportSize({ width, height: 780 });
        const measure = () =>
          page.locator('dialog.dg-modal').evaluate((d) => {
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
        let fit;
        await until(
          async () => (fit = await measure()).every(Boolean),
          () => theme + width + ': ' + fit,
        );
      }
    });
});
