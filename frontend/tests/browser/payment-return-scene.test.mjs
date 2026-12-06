import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { mkdir } from 'node:fs/promises';
import { chromium } from 'playwright-core';
import { frontendServer } from './server.mjs';

let browser;
let server;
const require = createRequire(import.meta.url);
const evidence = process.env.DG_PAYMENT_EVIDENCE;
const screens = [[320,600],[390,844],[768,1024],[1366,900],[1920,1080]];

before(async () => {
  process.env.DG_TEST_BUILD = 'dist/payment-fixture/browser';
  server = await frontendServer();
  browser = await chromium.launch({ executablePath: process.env.CHROME_PATH || undefined });
  if (evidence) await mkdir(evidence, { recursive: true });
});

after(async () => {
  await browser?.close();
  await server?.close();
});

const set = (page, value) => page.locator(`[data-fixture="${value}"]`).evaluate((el) => el.click());
const state = (page, value) => page.locator(`[data-state="${value}"]`).waitFor();

for (const [status, title, paths, surface] of [
  ['success', '¡Pago exitoso!', 1, 'rgb(0, 126, 79)'],
  ['failure', 'Pago rechazado', 2, 'rgb(198, 40, 56)'],
]) {
  test(`el resultado ${status} dibuja el símbolo y cubre la pantalla después de la salida`, async (t) => {
    const page = await browser.newPage({ viewport: { width: 390, height: 844 } });
    t.after(() => page.close());
    await page.goto(server.url);
    await state(page, 'unavailable');
    await set(page, 'pending');
    await state(page, 'pending');
    await set(page, status);
    await page.locator('[data-leaving]').waitFor();
    assert.equal(await page.locator('.result').count(), 0);
    await state(page, status);
    await page.getByRole('heading', { name: title }).waitFor();
    assert.equal(await page.locator('.symbol path').count(), paths);
    const stroke = page.locator('.symbol path').first();
    assert.ok(parseFloat(await stroke.evaluate((el) => getComputedStyle(el).strokeDashoffset)) > 0);
    for (const [width, height] of screens) {
      await page.setViewportSize({ width, height });
      await page.locator('.wave').evaluate((el) => Promise.all(el.getAnimations().map((a) => a.finished)));
      assert.equal(await stroke.evaluate((el) => parseFloat(getComputedStyle(el).strokeDashoffset)), 0);
      assert.ok(await page.locator('.wave').evaluate((el) => {
        const wave = el.getBoundingClientRect();
        const scene = el.closest('.experience').getBoundingClientRect();
        return [scene.left, scene.right].every((x) => [scene.top, scene.bottom].every((y) =>
          Math.hypot(x - wave.left - wave.width / 2, y - wave.top - wave.height / 2) <= wave.width / 2));
      }), `${width}×${height}`);
      assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true);
    }
    assert.equal(await page.locator('.experience').evaluate((el) => getComputedStyle(el).backgroundColor), surface);
    await page.addScriptTag({ path: require.resolve('axe-core/axe.min.js') });
    assert.deepEqual(await page.evaluate(async () => (await window.axe.run(document.querySelector('.experience'), {
      runOnly: { type: 'tag', values: ['wcag2a', 'wcag2aa', 'wcag21aa'] },
    })).violations.map(({ id, nodes }) => [id, nodes.map((n) => n.target)])), []);
    if (evidence) {
      await page.setViewportSize({ width: 390, height: 844 });
      await page.locator('.experience').screenshot({ path: `${evidence}/fixture-${status}.png` });
    }
    await set(page, 'pending');
    await state(page, 'pending');
    assert.equal(await page.locator('.transfer path').count(), 2);
  });
}

test('solo la consulta activa mueve las flechas y puede detenerse con movimiento reducido', async (t) => {
  const page = await browser.newPage();
  t.after(() => page.close());
  await page.goto(server.url);
  const arrow = page.locator('.arrow-right');
  await state(page, 'unavailable');
  assert.equal(await arrow.evaluate((el) => el.getAnimations().length), 0);
  await set(page, 'verifying');
  await state(page, 'verifying');
  assert.match(await arrow.evaluate((el) => getComputedStyle(el).animationName), /transfer-right/);
  assert.match(await page.locator('.arrow-left').evaluate((el) => getComputedStyle(el).animationName), /transfer-left/);
  assert.match(await page.getByRole('status').textContent(), /Pago en proceso/);
  assert.doesNotMatch(await page.locator('main').innerText(), /Consulta tu pedido/);
  await page.emulateMedia({ reducedMotion: 'reduce' });
  assert.equal(await page.locator('.experience').evaluate((el) => el.getAnimations({ subtree: true }).length), 0);
  await page.emulateMedia({ reducedMotion: 'no-preference' });
  await set(page, 'pending');
  await state(page, 'pending');
  assert.equal(await arrow.evaluate((el) => el.getAnimations().length), 0);
});

test('cambiar el resultado o desmontar cancela la transición anterior', async (t) => {
  const page = await browser.newPage();
  t.after(() => page.close());
  await page.clock.install();
  await page.goto(server.url);
  await set(page, 'success');
  await page.locator('[data-leaving]').waitFor();
  await set(page, 'unavailable');
  await page.clock.fastForward(1000);
  await state(page, 'unavailable');
  assert.equal(await page.locator('.result').count(), 0);
  await set(page, 'failure');
  await page.locator('[data-leaving]').waitFor();
  await set(page, 'destroy');
  await page.clock.fastForward(1000);
  await page.locator('dg-payment-scene').waitFor({ state: 'detached' });
  assert.equal(await page.evaluate(() => document.getAnimations().length), 0);
});
