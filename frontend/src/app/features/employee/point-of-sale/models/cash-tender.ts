export const CASH_DENOMINATIONS = [20, 50, 100, 200, 500, 1000] as const;

/** Límite compatible con el patrón del backend ^\d{1,10}(\.\d{1,2})?$ */
export const MAX_TENDER_CENTS = 9_999_999_999_99n;

export interface TenderState {
  readonly raw: string;
  readonly cents: bigint | null;
  readonly history: readonly bigint[];
}

export interface TenderSummary {
  readonly valid: boolean;
  readonly sufficient: boolean;
  readonly receivedCents: bigint;
  readonly missingCents: bigint;
  readonly changeCents: bigint;
}

export function formatCentsValue(value: bigint): string {
  const safe = value < 0n ? 0n : value;
  const pesos = safe / 100n;
  const dec = (safe % 100n).toString().padStart(2, '0');
  return `${pesos}.${dec}`;
}

export function parseTenderCents(raw: string): bigint | null {
  const cleaned = raw.trim();
  if (!cleaned) return 0n;
  if (!/^\d{1,10}([.,]\d{1,2})?$/.test(cleaned)) {
    return null;
  }
  const [whole, frac = ''] = cleaned.split(/[.,]/);
  const cents = BigInt(whole) * 100n + BigInt(frac.padEnd(2, '0'));
  if (cents < 0n || cents > MAX_TENDER_CENTS) {
    return null;
  }
  return cents;
}

export function emptyTenderState(): TenderState {
  return { raw: '', cents: 0n, history: [] };
}

export function applyManualTender(raw: string): TenderState {
  const trimmed = raw.trim();
  if (!trimmed) {
    return emptyTenderState();
  }
  const parsed = parseTenderCents(trimmed);
  return {
    raw,
    cents: parsed,
    history: [],
  };
}

export function addCashDenomination(state: TenderState, pesos: number): TenderState {
  if (state.cents === null || !Number.isSafeInteger(pesos) || pesos <= 0) {
    return state;
  }
  const base = state.cents;
  const delta = BigInt(pesos) * 100n;
  const next = base + delta;
  if (next > MAX_TENDER_CENTS) {
    return state;
  }
  return {
    raw: formatCentsValue(next),
    cents: next,
    history: [...state.history, delta],
  };
}

export function undoCashDenomination(state: TenderState): TenderState {
  if (!state.history.length) {
    return state;
  }
  const nextHistory = state.history.slice(0, -1);
  const delta = state.history[state.history.length - 1];
  const base = state.cents ?? 0n;
  const next = base > delta ? base - delta : 0n;
  return {
    raw: next === 0n ? '' : formatCentsValue(next),
    cents: next,
    history: nextHistory,
  };
}

export function setExactTender(totalCents: bigint): TenderState {
  if (totalCents < 0n || totalCents > MAX_TENDER_CENTS) {
    return { raw: formatCentsValue(totalCents), cents: null, history: [] };
  }
  return applyManualTender(formatCentsValue(totalCents));
}

export function evaluateTender(totalCents: bigint, state: TenderState): TenderSummary {
  if (state.cents === null) {
    return {
      valid: false,
      sufficient: false,
      receivedCents: 0n,
      missingCents: totalCents,
      changeCents: 0n,
    };
  }
  const receivedCents = state.cents;
  const diff = receivedCents - totalCents;
  const sufficient = receivedCents >= totalCents && totalCents > 0n;
  return {
    valid: true,
    sufficient,
    receivedCents,
    missingCents: diff < 0n ? -diff : 0n,
    changeCents: diff > 0n ? diff : 0n,
  };
}
