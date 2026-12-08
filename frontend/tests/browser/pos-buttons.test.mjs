import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { chromium } from 'playwright-core';

let browser;
const evidence = process.env.DG_POS_BUTTONS_EVIDENCE;

before(async () => {
  browser = await chromium.launch({ executablePath: process.env.CHROME_PATH || undefined });
  if (evidence) await mkdir(evidence, { recursive: true });
});

after(async () => {
  await browser?.close();
});

const expected = {
  light: {
    exact: ['rgb(240, 240, 240)', 'rgb(23, 23, 23)', 'rgb(204, 204, 204)'],
    charge: ['rgb(21, 128, 61)', 'rgb(255, 255, 255)'],
  },
  dark: {
    exact: ['rgb(39, 39, 42)', 'rgb(228, 228, 231)', 'rgb(82, 82, 91)'],
    charge: ['rgb(74, 222, 128)', 'rgb(5, 46, 22)'],
  },
  cocoa: {
    exact: ['rgb(233, 220, 206)', 'rgb(101, 67, 47)', 'rgb(196, 169, 145)'],
    charge: ['rgb(23, 100, 71)', 'rgb(255, 255, 255)'],
  },
  burgundy: {
    exact: ['rgb(248, 238, 238)', 'rgb(36, 25, 27)', 'rgb(233, 214, 216)'],
    charge: ['rgb(21, 128, 61)', 'rgb(255, 255, 255)'],
  },
};

for (const theme of ['light', 'dark', 'cocoa', 'burgundy']) {
  test(`Importe exacto y Confirmar cobro tienen estados diferenciados en ${theme}`, async (t) => {
    const page = await browser.newPage({ viewport: { width: 720, height: 720 } });
    t.after(() => page.close());
    await page.goto(pathToFileURL(resolve('tests/browser/pos-buttons-fixture.html')).href);
    await page.evaluate((value) => window.setEvidenceTheme(value), theme);
    await page.waitForTimeout(200);

    const exact = page.getByRole('button', { name: 'Importe exacto disponible' });
    const exactDisabled = page.getByRole('button', { name: 'Importe exacto deshabilitado' });
    const charge = page.getByRole('button', { name: 'Confirmar cobro disponible' });
    const chargeDisabled = page.getByRole('button', { name: 'Confirmar cobro deshabilitado' });

    assert.deepEqual(await exact.evaluate((el) => {
      const style = getComputedStyle(el);
      return [style.backgroundColor, style.color, style.borderTopColor];
    }), expected[theme].exact);
    assert.deepEqual(await charge.evaluate((el) => {
      const style = getComputedStyle(el);
      return [style.backgroundColor, style.color];
    }), expected[theme].charge);
    assert.equal(await exactDisabled.isDisabled(), true);
    assert.equal(await chargeDisabled.isDisabled(), true);

    const exactDisabledBackground = await exactDisabled.evaluate((el) => getComputedStyle(el).backgroundColor);
    const chargeDisabledBackground = await chargeDisabled.evaluate((el) => getComputedStyle(el).backgroundColor);
    assert.notEqual(exactDisabledBackground, expected[theme].exact[0]);
    assert.notEqual(chargeDisabledBackground, expected[theme].charge[0]);

    const exactBase = await exact.evaluate((el) => getComputedStyle(el).backgroundColor);
    await exact.hover();
    await page.waitForTimeout(190);
    assert.notEqual(await exact.evaluate((el) => getComputedStyle(el).backgroundColor), exactBase);

    const chargeBase = await charge.evaluate((el) => getComputedStyle(el).backgroundColor);
    await charge.hover();
    await page.waitForTimeout(190);
    assert.notEqual(await charge.evaluate((el) => getComputedStyle(el).backgroundColor), chargeBase);

    await page.mouse.move(0, 0);
    if (evidence) {
      await page.screenshot({
        path: `${evidence}/pos-buttons-${theme}.png`,
        fullPage: true,
      });
    }
  });
}
