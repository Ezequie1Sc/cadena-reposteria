// Pestañas abiertas durante un despliegue: los archivos anteriores ya no existen.
import { describe, test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';
import { apiAnswer } from './branch-fixture.mjs';
import { frontendServer } from './server.mjs';
import { staffBranches } from './staff-fixture.mjs';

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

async function start(t, { preload = true, width = 1280, theme = 'light' } = {}) {
  const session = await browser.newContext({
    viewport: { width, height: 800 },
    reducedMotion: 'reduce',
  });
  t.after(() => session.close());
  const page = await session.newPage();
  page.setDefaultTimeout(9000);
  await page.addInitScript(
    ([save, name]) => {
      localStorage.setItem('dg-theme', name);
      if (save) Object.defineProperty(navigator, 'connection', { value: { saveData: true } });
    },
    [!preload, theme],
  );
  // online: todo responde. html: fallo original. gone: 404. offline: sin red.
  const state = { mode: 'online', release: false, chunks: 0 };
  await page.route('**/*', async (route) => {
    const request = route.request();
    const path = new URL(request.url()).pathname;
    if (path.startsWith('/api/')) {
      const name = path.slice(4);
      return route.fulfill({
        json: name === '/reportes/canales' ? {} : apiAnswer(name, request.method(), staffBranches),
      });
    }
    if (/^\/chunk-.*\.js$/.test(path)) {
      state.chunks++;
      if (state.mode === 'html')
        return route.fulfill({ contentType: 'text/html', body: '<!doctype html>' });
      if (state.mode === 'gone') return route.fulfill({ status: 404 });
      if (state.mode === 'offline') return route.abort('internetdisconnected');
    }
    if (state.release && path === '/' && request.resourceType() === 'fetch')
      return route.fulfill({
        contentType: 'text/html',
        body: '<script src="main-NUEVA.js" type="module"></script>',
      });
    return route.continue();
  });
  await page.goto(server.url + '/login');
  await page.locator('#email').fill('qa@example.org');
  await page.locator('#password').fill('password-de-prueba');
  await page.waitForLoadState('networkidle');
  return {
    page,
    state,
    dialog: page.getByRole('alertdialog'),
    enter: () => page.getByRole('button', { name: 'Iniciar sesión' }).click(),
  };
}
const technical = (page) => page.getByText(/dynamically imported|Failed to fetch|module script/i);

describe('Recuperación tras un despliegue', { concurrency: 3 }, () => {
  for (const mode of ['html', 'gone'])
    test(`Una pestaña anterior entra y navega aunque sus archivos ya no existan (${mode})`, async (t) => {
      const { page, state, enter, dialog } = await start(t);
      state.mode = mode;
      state.release = true;
      await enter();
      await page.waitForURL('**/admin/dashboard');
      for (const section of ['sales', 'inventory', 'branches']) {
        await page
          .locator(`a[href="/admin/${section}"]`)
          .first()
          .evaluate((element) => element.click());
        await page.waitForURL('**/admin/' + section);
      }
      assert.equal(await dialog.count(), 0);
      assert.equal(await technical(page).count(), 0);
    });

  for (const mode of ['html', 'gone'])
    test(`Sin descarga previa explica la versión nueva y recarga (${mode})`, async (t) => {
      const { page, state, enter, dialog } = await start(t, { preload: false });
      state.mode = mode;
      state.release = true;
      await enter();
      await dialog.getByText('Hay una versión nueva').waitFor();
      assert.equal(await technical(page).count(), 0);
      state.mode = 'online';
      state.release = false;
      await Promise.all([
        page.waitForEvent('load'),
        dialog.getByRole('button', { name: 'Actualizar página' }).click(),
      ]);
      await page.locator('#email').fill('qa@example.org');
      await page.locator('#password').fill('password-de-prueba');
      await enter();
      await page.waitForURL('**/admin/dashboard');
    });

  test('Sin conexión no anuncia otra versión y reintenta sin perder la sesión', async (t) => {
    const { page, state, enter, dialog } = await start(t, { preload: false });
    state.mode = 'offline';
    await enter();
    await dialog.getByText('No se pudo abrir esta sección').waitFor();
    await dialog.getByRole('button', { name: 'Reintentar' }).click();
    await dialog.getByText('No se pudo abrir esta sección').waitFor();
    assert.equal(await technical(page).count(), 0);
    state.mode = 'online';
    await dialog.getByRole('button', { name: 'Reintentar' }).click();
    await page.waitForURL('**/admin/dashboard');
    assert.equal(await dialog.count(), 0);
  });

  test('La precarga no bloquea el acceso ni consulta datos sin autenticación', async (t) => {
    const session = await browser.newContext({ reducedMotion: 'reduce' });
    t.after(() => session.close());
    const page = await session.newPage();
    page.setDefaultTimeout(9000);
    const api = [];
    let pending = 0;
    // La precarga queda retenida hasta que el acceso responda: no depende de la velocidad.
    let release;
    const held = new Promise((ready) => (release = ready));
    t.after(() => release());
    await page.route('**/api/**', (route) => {
      api.push(new URL(route.request().url()).pathname);
      return route.fulfill({ status: 401, json: { detail: 'Credenciales incorrectas' } });
    });
    await page.route('**/chunk-*.js', async (route) => {
      // Los archivos de la propia pantalla de acceso llegan antes de mostrarla.
      if (await page.locator('#email').count()) {
        pending++;
        await held;
        pending--;
      }
      await route.continue().catch(() => {});
    });
    await page.goto(server.url + '/login');
    await page.locator('#email').fill('qa@example.org');
    await page.locator('#password').fill('password-de-prueba');
    for (let i = 0; !pending && i < 90; i++) await page.waitForTimeout(100);
    assert.ok(pending > 0, 'el panel todavía se está descargando');
    assert.deepEqual(api, [], 'sin sesión solo se descargan archivos públicos');
    await page.getByRole('button', { name: 'Iniciar sesión' }).click();
    await page.getByText('Credenciales incorrectas').first().waitFor();
    assert.ok(pending > 0, 'el acceso respondió antes de terminar la precarga');
    release();
    await page.waitForLoadState('networkidle');
    assert.deepEqual(api, ['/api/auth/login']);
    assert.equal(new URL(page.url()).pathname, '/login');
  });

  test('El retorno de un pago no descarga el panel', async (t) => {
    const { page, state } = await start(t, { preload: false });
    await page.addInitScript(() =>
      Object.defineProperty(navigator, 'connection', { value: undefined }),
    );
    state.chunks = 0;
    await page.goto(server.url + '/pago/exito');
    await page.waitForLoadState('networkidle');
    assert.ok(state.chunks < 15, 'archivos descargados: ' + state.chunks);
  });

  for (const theme of ['light', 'dark', 'cocoa', 'burgundy'])
    test(`El aviso es accesible y cabe en 320 px: ${theme}`, async (t) => {
      const { page, state, enter, dialog } = await start(t, { preload: false, width: 320, theme });
      state.mode = 'gone';
      state.release = true;
      await enter();
      await dialog.waitFor();
      await page.addScriptTag({ path: 'node_modules/axe-core/axe.min.js' });
      const issues = await page.evaluate(async () =>
        (
          await window.axe.run('dialog[role=alertdialog]', {
            runOnly: ['wcag2a', 'wcag2aa', 'wcag21aa'],
          })
        ).violations.map((v) => v.id),
      );
      assert.deepEqual(issues, []);
      assert.ok(await dialog.evaluate((box) => box.scrollWidth <= box.clientWidth));
    });
});
