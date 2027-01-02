import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { mkdir } from 'node:fs/promises';
import { chromium } from 'playwright-core';
import { frontendServer } from './server.mjs';

const require = createRequire(import.meta.url);
const themes = ['light', 'dark', 'cocoa', 'burgundy'];
const screens = [
  ['mobile-small', 320, 600],
  ['mobile', 390, 844],
  ['tablet', 768, 1024],
  ['desktop', 1366, 900],
  ['desktop-large', 1920, 1080],
];
const routes = ['exitoso', 'rechazado', 'pendiente'];
let browser;
let server;

before(async () => {
  server = await frontendServer();
  browser = await chromium.launch({ executablePath: process.env.CHROME_PATH || undefined });
  if (process.env.DG_PAYMENT_EVIDENCE) {
    await mkdir(process.env.DG_PAYMENT_EVIDENCE, { recursive: true });
  }
});

after(async () => {
  await browser?.close();
  await server?.close();
});

for (const state of routes) {
  for (const theme of themes) {
    test(`${state} / ${theme}: carga directa, recarga, privacidad, axe y responsive`, async (t) => {
      const page = await browser.newPage({ reducedMotion: 'reduce' });
      t.after(() => page.close());
      const unexpectedRequests = [];
      const errors = [];
      page.on('console', (message) => {
        if (message.type() === 'error') errors.push(message.text());
      });
      page.on('pageerror', (error) => errors.push(error.message));
      await page.route('**/*', (route) => {
        const request = route.request();
        const url = new URL(request.url());
        if (url.origin !== server.url || url.pathname.startsWith('/api/') || request.method() !== 'GET') {
          unexpectedRequests.push(url.pathname);
          return route.abort();
        }
        return route.continue();
      });
      await page.addInitScript((value) => localStorage.setItem('dg-theme', value), theme);
      const query = new URLSearchParams({
        state: 'anything',
        status: 'approved',
        payment_id: 'secret-fixture-090',
        external_reference: '<img src=x onerror=alert(1)>',
        redirect: 'https://example.invalid/',
        appLink: 'javascript:alert(1)',
      });
      const url = server.url + '/pago/' + state + '?' + query;
      assert.equal((await page.goto(url)).status(), 200);
      assert.equal((await page.reload()).status(), 200);
      await page.getByRole('heading', { level: 1, name: 'Pago sin confirmar' }).waitFor();
      const headingColor = await page.getByRole('heading', { level: 1 }).evaluate((el) => getComputedStyle(el).color);
      assert.equal(headingColor, await page.locator('main').evaluate((el) => getComputedStyle(el).color));
      const current = new URL(page.url());
      assert.equal(current.origin + current.pathname, server.url + '/pago/' + state);
      assert.deepEqual([...current.searchParams], [...query]);
      assert.equal(await page.locator('html').getAttribute('data-theme'), theme);
      assert.equal(await page.getByRole('complementary').count(), 0);
      assert.equal(await page.locator('main a, main button').count(), 0);
      assert.doesNotMatch(await page.locator('main').innerText(), /Consulta tu pedido en DulceGestión|Abre DulceGestión/);
      assert.doesNotMatch(await page.locator('body').innerText(),
        /secret-fixture|example\.invalid|onerror|Pago confirmado|Pago aprobado|Compra completada|Pago exitoso|Pago rechazado/i);
      assert.equal(await page.locator('.return-main').evaluate((el) => getComputedStyle(el).animationName), 'none');
      assert.equal(await page.locator('img[src="x"]').count(), 0);
      assert.match(await page.locator('main').innerText(), /Todavía no pudimos confirmar el estado de tu pago/);
      assert.equal(await page.locator('[data-state]').getAttribute('data-state'), 'unavailable');
      assert.equal(await page.locator('.result').count(), 0);
      assert.equal(await page.locator('.transfer path').count(), 2);
      assert.equal(await page.locator('[data-fixture], .button-dots, #pay').count(), 0);
      await page.addScriptTag({ path: require.resolve('axe-core/axe.min.js') });
      const violations = await page.evaluate(async () => {
        const result = await window.axe.run({
          runOnly: { type: 'tag', values: ['wcag2a', 'wcag2aa', 'wcag21aa', 'wcag22aa'] },
        });
        return result.violations.map(({ id, nodes }) => ({ id, targets: nodes.map((node) => node.target) }));
      });
      assert.deepEqual(violations, []);

      for (const [screen, width, height] of screens) {
        await page.setViewportSize({ width, height });
        await page.evaluate(() => new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve))));
        assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), screen);
        if (process.env.DG_PAYMENT_EVIDENCE) {
          await page.screenshot({
            fullPage: true,
            path: `${process.env.DG_PAYMENT_EVIDENCE}/${state}-${theme}-${screen}.png`,
          });
        }
      }
      await page.addStyleTag({ content: 'html { font-size: 200%; }' });
      for (const width of [320, 360, 375, 390, 414, 430, 768, 1024, 1280, 1366, 1920]) {
        await page.setViewportSize({ width, height: 600 });
        assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true, `desborde a ${width}px`);
      }
      await page.keyboard.press('Tab');
      assert.equal(await page.evaluate(() => document.activeElement?.tagName), 'BODY');
      assert.deepEqual(unexpectedRequests, []);
      assert.deepEqual(errors, []);
    });
  }
}

test('admin y empleado siguen requiriendo autenticación', async (t) => {
  const page = await browser.newPage({ reducedMotion: 'reduce' });
  t.after(() => page.close());
  for (const path of ['/admin/dashboard', '/empleado/pos', '/employee/pos']) {
    await page.goto(server.url + path);
    await page.waitForURL('**/login');
  }
});

test('el estado neutral persiste después de la entrada y con API inaccesible', async (t) => {
  const page = await browser.newPage();
  t.after(() => page.close());
  await page.clock.install();
  await page.route('**/api/**', (route) => route.abort('failed'));
  await page.goto(server.url + '/pago/exitoso?status=approved');
  await page.locator('[data-state="unavailable"]').waitFor();
  assert.match(await page.locator('.transfer').evaluate((el) => getComputedStyle(el).animationName), /transfer-in/);
  assert.equal(await page.locator('.arrow-right').evaluate((el) => getComputedStyle(el).animationName), 'none');
  await page.clock.fastForward(120_000);
  await page.context().setOffline(true);
  assert.equal(await page.locator('.result').count(), 0);
  assert.equal(await page.getByRole('heading', { level: 1 }).textContent(), 'Pago sin confirmar');
});

test('la configuración Vercel conserva las rutas SPA y las cabeceras de privacidad', async () => {
  const { readFile } = await import('node:fs/promises');
  const config = JSON.parse(await readFile(new URL('../../vercel.json', import.meta.url), 'utf8'));
  const rule = config.rewrites.find(({ destination }) => destination === '/index.html');
  const rewrite = new RegExp('^' + rule.source + '$');
  for (const route of routes) assert.match('/pago/' + route, rewrite);
  for (const route of ['/login', '/admin/dashboard', '/empleado/pos']) assert.match(route, rewrite);
  for (const path of ['/api/pagos', '/.well-known/assetlinks.json', '/chunk-ANTERIOR.js', '/styles-ANTERIOR.css', '/config.json']) assert.doesNotMatch(path, rewrite);
  const headers = config.headers.find(({ source }) => source === '/pago/:path*').headers;
  assert.deepEqual(Object.fromEntries(headers.map(({ key, value }) => [key, value])), {
    'Referrer-Policy': 'no-referrer',
    'X-Robots-Tag': 'noindex',
  });
});
