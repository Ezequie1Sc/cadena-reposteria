import { test, before, after, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';
import { frontendServer } from '../browser/server.mjs';

let browser, server, p, errors;
process.env.DG_TEST_BUILD = 'dist/design-system/browser';
before(async () => {
  browser = await chromium.launch(
    process.env.CHROME_PATH ? { executablePath: process.env.CHROME_PATH } : { channel: 'chrome' },
  );
  server = await frontendServer();
});
after(async () => {
  await browser?.close();
  await server?.close();
});
beforeEach(async () => {
  p = await browser.newPage({ viewport: { width: 1440, height: 900 } });
  p.setDefaultTimeout(5000);
  errors = [];
  p.on('pageerror', (err) => errors.push(err.message));
  await p.goto(server.url);
  await p.waitForSelector('#name');
  await p.evaluate(() => document.fonts.ready);
});
afterEach(async () => {
  await p.close();
  assert.deepEqual(errors, []);
});
const tab = (i) => p.locator('nav button').nth(i).click();
const theme = (i) => p.locator('.themes button').nth(i).click();
const field = (name) => p.locator('[formcontrolname="' + name + '"]');
const state = (name, value) =>
  p.locator('dg-field[data-state="' + value + '"] [formcontrolname="' + name + '"]').waitFor();
const settle = () =>
  p.evaluate(
    () =>
      new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(() => resolve()))),
  );
test('Seis secciones, cuatro temas y ocho anchos sin desbordamiento ni persistencia', async () => {
  await p.emulateMedia({ reducedMotion: 'reduce' });
  for (const width of [320, 360, 390, 430, 768, 1024, 1280, 1440]) {
    await p.setViewportSize({ width, height: 760 });
    for (let t = 0; t < 4; t++) {
      await theme(t);
      for (let i = 0; i < 6; i++) {
        await tab(i);
        await settle();
        assert.equal(
          await p.evaluate(() => document.documentElement.scrollWidth),
          width,
          [width, t, i].join('/'),
        );
      }
    }
  }
  assert.equal(await p.evaluate(() => localStorage.length), 0);
});
test('Accesibilidad con axe en los cuatro temas, incluido el diálogo', async () => {
  await p.addScriptTag({ path: 'node_modules/axe-core/axe.min.js' });
  for (let t = 0; t < 4; t++) {
    await theme(t);
    for (let i = 0; i < 6; i++) {
      await tab(i);
      if (i === 3) await p.getByText('800 px', { exact: true }).click();
      await p.waitForTimeout(280);
      const violations = await p.evaluate(async () =>
        (await window.axe.run()).violations.map((v) => [
          v.id,
          v.nodes[0].target,
          v.nodes[0].failureSummary,
        ]),
      );
      assert.deepEqual(violations, [], JSON.stringify([t, i, violations]));
      if (i === 3) {
        await p.keyboard.press('Escape');
        await p.waitForSelector('dialog[open]', { state: 'hidden' });
      }
    }
  }
});
test('Corrección, foco, duplicidad simulada y conservación de los datos', async () => {
  const save = p.locator('button[type=submit]');
  assert.equal(await p.locator('[aria-invalid=true]').count(), 0);
  await save.click();
  await p.waitForSelector('#name:focus[aria-invalid=true]');
  assert.equal(await p.locator('[aria-invalid=true]').count(), 3);
  await field('name').fill('a');
  await p.getByText(/al menos 3/).waitFor();
  await field('name').fill('Tarta de nuez');
  await field('category').selectOption({ label: 'Pasteles' });
  await field('price').fill('-1');
  await state('price', 'invalid');
  await field('price').fill('135.50');
  await state('stock', 'neutral');
  await field('delivery').check();
  await field('delivery').uncheck();
  await p.locator('.simulate input').check();
  await save.click();
  await p.locator('button[type=submit]:disabled').waitFor();
  await p.evaluate(() => document.querySelector('form').requestSubmit());
  await p.getByText(/ya está registrado/).waitFor();
  assert.equal(await field('price').inputValue(), '135.50');
  assert.equal(await p.locator('#name:focus').count(), 1);
  assert.equal(await p.locator('dg-alert').count(), 0);
  await field('name').fill('Tarta de canela');
  await state('name', 'valid');
  await save.click();
  await p.getByText(/Validación completada/).waitFor();
});
test('Solo lectura, pendiente, contraseña y archivos locales', async () => {
  await tab(1);
  await state('disabled', 'disabled');
  await state('read', 'readonly');
  await field('invalid').fill('a@example.mx');
  await state('invalid', 'valid');
  await field('pending').fill('ok');
  await state('pending', 'pending');
  await state('pending', 'valid');
  await p.locator('.dg-reveal').click();
  assert.equal(await field('password').getAttribute('type'), 'text');
  const select = p.locator('select');
  await select.focus();
  await p.keyboard.press('ArrowDown');
  assert.equal(await select.inputValue(), 'Centro');
  await tab(2);
  const image = p.locator('input[type=file]').first();
  await image.setInputFiles({ name: 'x.txt', mimeType: 'text/plain', buffer: Buffer.from('x') });
  await p.getByText(/Selecciona una imagen/).waitFor();
  await image.setInputFiles('public/dulcegestion-identidad/dulcegestion-icono.png');
  await p.locator('img.preview').waitFor();
  await p.getByText('Quitar imagen').click();
  assert.equal(await image.inputValue(), '');
});
test('Diálogos, foco, desplazamiento interno y protección durante el envío', async () => {
  await tab(3);
  const panel = p.locator('dialog[open]');
  for (const width of [460, 600, 800, 920, 1080]) {
    const button = p.getByText(width + ' px', { exact: true });
    await button.click();
    await panel.waitFor();
    assert.equal(await panel.evaluate((d) => d.offsetWidth), width);
    assert.equal(await panel.evaluate((d) => getComputedStyle(d).animationDuration), '0.22s');
    await p.keyboard.press('Escape');
    await panel.waitFor({ state: 'hidden' });
    assert.ok(await button.evaluate((el) => document.activeElement === el));
  }
  await p.setViewportSize({ width: 320, height: 490 });
  await p.getByText('1080 px', { exact: true }).click();
  await panel.locator('input:focus').waitFor();
  await panel.locator('input').first().fill('María');
  assert.ok(
    await panel.evaluate((d) => {
      const body = d.querySelector('.dg-body'),
        foot = d.querySelector('footer');
      const y = foot.offsetTop;
      body.scrollTop = 400;
      return (
        body.scrollTop > 0 &&
        foot.offsetTop === y &&
        d.offsetWidth <= 320 &&
        d.scrollHeight <= d.clientHeight + 1
      );
    }),
  );
  await panel.locator('button[type=submit]').click();
  await p.keyboard.press('Escape');
  await panel.locator('dg-alert').waitFor();
  await p.keyboard.press('Escape');
  await panel.waitFor({ state: 'hidden' });
  await p.getByText('Eliminar', { exact: true }).first().click();
  assert.equal(await panel.locator(':focus').innerText(), 'Cancelar');
});
test('Onda sincronizada, reserva de altura, reintento y movimiento reducido', async () => {
  await tab(4);
  await settle();
  assert.equal(await p.locator('.shape').count(), 10);
  const waves = () =>
    p.evaluate(() =>
      document
        .getAnimations()
        .filter((a) => a.animationName?.includes('dg-sweep'))
        .map((a) => [a.effect.getTiming().duration, a.currentTime - a.effect.getTiming().delay]),
    );
  const timings = await waves();
  assert.ok(timings.length > 10);
  assert.ok(
    timings.every(([duration, time]) => duration === 1320 && Math.abs(time - timings[0][1]) < 20),
  );
  const view = p.locator('dg-skeleton').first();
  for (const i of [0, 1, 2, 3]) {
    await p.locator('.results button').nth(i).click();
    await settle();
    assert.equal((await view.boundingBox()).height, 210);
  }
  await p.getByText('Reintentar').click();
  await view.locator('[aria-busy=true]').waitFor();
  await p.emulateMedia({ reducedMotion: 'reduce' });
  await settle();
  assert.deepEqual(await waves(), []);
  await p.getByText('Simular demora').click();
  await view.locator('[role=alert]').waitFor();
  assert.equal(await view.locator('.dg-loading').count(), 0);
  await p.getByText('Reintentar').click();
  await view.locator('[aria-busy=true]').waitFor();
});
