import { test } from 'node:test';
import assert from 'node:assert/strict';

import {
  MAX_TENDER_CENTS,
  parseTenderCents,
  emptyTenderState as empty,
  applyManualTender as applyManual,
  addCashDenomination as addDenom,
  undoCashDenomination as undo,
  setExactTender as setExact,
  evaluateTender as evaluate,
} from '../models/cash-tender.ts';

test('Suma repetida de una misma denominación (+$100 x2 = $200, +$1000 x5 = $5000)', () => {
  let s = empty();
  s = addDenom(s, 100);
  s = addDenom(s, 100);
  assert.equal(s.cents, 20000n);
  assert.equal(s.raw, '200.00');

  let big = empty();
  for (let i = 0; i < 5; i++) big = addDenom(big, 1000);
  assert.equal(big.cents, 500000n);
  assert.equal(big.raw, '5000.00');
});

test('Suma de diferentes denominaciones (+$500 + $200 + $100 = $800 y >$2500)', () => {
  let s = addDenom(addDenom(addDenom(empty(), 500), 200), 100);
  assert.equal(s.cents, 80000n);

  let s2 = addDenom(addDenom(addDenom(empty(), 1000), 1000), 500);
  assert.equal(s2.cents, 250000n);
  assert.equal(s2.raw, '2500.00');
});

test('Entrada manual combinada con botones acumulativos ($2500 + $200 + $100 = $2800)', () => {
  let s = applyManual('2500');
  s = addDenom(s, 200);
  assert.equal(s.raw, '2700.00');
  s = addDenom(s, 100);
  assert.equal(s.raw, '2800.00');
  const summary = evaluate(241300n, s);
  assert.equal(summary.sufficient, true);
  assert.equal(summary.changeCents, 38700n);
});

test('Casos de cambio: insuficiente, exacto y superior ($413)', () => {
  const total = 41300n;
  const low = evaluate(total, addDenom(empty(), 200));
  assert.equal(low.sufficient, false);
  assert.equal(low.missingCents, 21300n);
  assert.equal(low.changeCents, 0n);

  const exact = evaluate(total, setExact(total));
  assert.equal(exact.sufficient, true);
  assert.equal(exact.missingCents, 0n);
  assert.equal(exact.changeCents, 0n);

  const high = evaluate(total, addDenom(empty(), 500));
  assert.equal(high.sufficient, true);
  assert.equal(high.changeCents, 8700n);
});

test('Deshacer, Limpiar y protección contra negativos', () => {
  let s = addDenom(addDenom(empty(), 500), 200);
  s = undo(s);
  assert.equal(s.cents, 50000n);
  s = undo(s);
  assert.equal(s.cents, 0n);
  s = undo(s);
  assert.equal(s.cents, 0n);
});

test('Rechaza negativos, NaN, Infinity, texto y >2 decimales; conserva precisión en centavos', () => {
  for (const bad of ['-50', 'NaN', 'Infinity', 'abc', '10.123', '12.3.4']) {
    const s = applyManual(bad);
    assert.equal(s.cents, null, `Debió rechazar: ${bad}`);
    assert.equal(evaluate(10000n, s).valid, false);
  }
  const exactCents = applyManual('19.99');
  assert.equal(exactCents.cents, 1999n);
  const plus20 = addDenom(exactCents, 20);
  assert.equal(plus20.cents, 3999n);
  assert.equal(plus20.raw, '39.99');
});

test('Acepta coma decimal y rechaza separadores agrupados o ambiguos', () => {
  assert.equal(parseTenderCents('1,25'), 125n);
  for (const bad of ['1,2,3', ',', '1,000', '1,234.56', '1.234,56', '1 000', '10000000000']) {
    assert.equal(parseTenderCents(bad), null, bad);
  }
  const invalid = applyManual('1,2,3');
  assert.equal(addDenom(invalid, 20), invalid);
  assert.deepEqual(empty(), { raw: '', cents: 0n, history: [] });
});

test('Respeta el máximo con entrada manual, denominaciones e importe exacto', () => {
  const maximum = applyManual('9999999999.99');
  assert.equal(maximum.cents, MAX_TENDER_CENTS);
  assert.equal(addDenom(maximum, 20), maximum);
  assert.equal(evaluate(MAX_TENDER_CENTS, setExact(MAX_TENDER_CENTS)).sufficient, true);
  assert.equal(setExact(MAX_TENDER_CENTS + 1n).cents, null);
  assert.equal(setExact(-1n).cents, null);
});
