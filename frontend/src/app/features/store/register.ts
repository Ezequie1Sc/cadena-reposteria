import { Component, computed, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { FormsModule } from '@angular/forms';
import {
  Subject,
  catchError,
  map,
  of,
  switchMap,
  timer,
  forkJoin,
} from 'rxjs';

import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { HttpErrorResponse } from '@angular/common/http';

import { errorMessage } from '../../core/http/api';

import {
  Sale,
  Method,
  Payment,
  cents,
  currency,
} from '../employee/point-of-sale/models/pos';
import {
  CASH_DENOMINATIONS,
  addCashDenomination,
  applyManualTender,
  emptyTenderState,
  evaluateTender,
  formatCentsValue,
  parseTenderCents,
  setExactTender,
  undoCashDenomination,
  type TenderState,
} from '../employee/point-of-sale/models/cash-tender';

import { printTicketHtml } from '../commerce/print-ticket';
import { Item, Named, Shift, StorePage } from './common';
import { AnimatedNumber } from '../../shared/charts/animated-number';
import { DgBadge } from '../../shared/ui/badge';
import { PosStepperComponent } from '../../shared/ui/pos-stepper';

interface Basket {
  productos: {
    producto_id: number;
    cantidad: number;
  }[];
}

interface Charge {
  sesion_id: number;
  compra?: Basket;
  carrito_id?: number;
  metodo: string;
  efectivo_recibido?: string;
  referencia?: string;
  verificado?: boolean;
}

interface Receipt {
  id: number;
  numero_ticket: string;
  venta: Sale;
  pagos: Payment[];
  metodos: Record<number, string>;
  cambio: string | null;
  efectivo_recibido: string | null;
}

interface Intent {
  key: string;
  body: Charge;
  quotedTotal?: string;
}

interface Held {
  id: number;
  contenido: Basket;
}

@Component({
  imports: [
    FormsModule,
    RouterLink,
    AnimatedNumber,
    DgBadge,
    PosStepperComponent,
  ],
  templateUrl: './register.html',
  styleUrl: './register.css',
})
export class RegisterPage extends StorePage {
  readonly denominations = CASH_DENOMINATIONS;

  // ========================================
  // ESTADO DEL CATÁLOGO Y CAJA
  // ========================================

  readonly shift = signal<Shift | null>(null);
  readonly rows = signal<Item[]>([]);
  readonly categories = signal<Named[]>([]);
  readonly methods = signal<Method[]>([]);

  readonly lines = signal<{ p: Item; n: number }[]>([]);

  readonly itemCount = computed(() =>
    this.lines().reduce((sum, line) => sum + line.n, 0),
  );

  // ========================================
  // CÁLCULOS MONETARIOS Y EFECTIVO ACUMULATIVO
  // ========================================

  readonly total = computed(() =>
    this.lines().reduce(
      (sum, line) => sum + cents(line.p.precio) * BigInt(line.n),
      0n,
    ),
  );

  readonly currency = currency;
  readonly totalNumber = computed(() => Number(this.total()) / 100);

  readonly tender = signal<TenderState>(emptyTenderState());
  readonly received = computed(() => this.tender().raw);
  readonly tenderSummary = computed(() => evaluateTender(this.total(), this.tender()));
  readonly canUndoCash = computed(() => this.tender().history.length > 0);
  readonly receivedCents = computed(() => this.tenderSummary().receivedCents);

  readonly change = computed(() => {
    const s = this.tenderSummary();
    if (!s.valid) return null;
    return s.receivedCents - this.total();
  });

  // ========================================
  // ESTADO DE LA OPERACIÓN Y ETAPAS
  // ========================================

  readonly pending = signal<Intent | null>(null);
  readonly ticket = signal<Receipt | null>(null);
  readonly confirmed = signal<Receipt | null>(null);
  readonly rejected = signal(false);
  private successTimer: ReturnType<typeof setTimeout> | null = null;
  readonly paying = signal(false);
  readonly loading = signal(true);
  readonly catalogError = signal('');
  readonly blocked = signal(false);

  readonly currentStep = computed<1 | 2 | 3>(() => {
    if (this.ticket()) return 3;
    if (this.paying() || this.pending()) return 2;
    return 1;
  });

  readonly stageTitle = computed(() => {
    switch (this.currentStep()) {
      case 3:
        return 'Venta completada';
      case 2:
        return 'Finalizar venta';
      default:
        return 'Punto de venta';
    }
  });

  readonly stageDescription = computed(() => {
    switch (this.currentStep()) {
      case 3:
        return 'Consulta el comprobante y finaliza la operación.';
      case 2:
        return 'Selecciona el método de pago y confirma el cobro.';
      default:
        return 'Selecciona los productos que deseas agregar a la venta.';
    }
  });

  readonly pendingAmountDisplay = computed(() => {
    const op = this.pending();
    return op?.quotedTotal ? this.peso(op.quotedTotal) : null;
  });

  readonly key =
    'dg.sale.v32.' +
    this.auth.user()!.id +
    '.' +
    this.auth.user()!.sucursal_id;

  // ========================================
  // VENTAS PAUSADAS
  // ========================================

  readonly held = signal<Held[]>([]);
  readonly heldId = signal<number | null>(null);
  readonly heldVisible = signal(false);
  heldOffset = 0;

  // ========================================
  // FOTOGRAFÍAS Y FILTROS
  // ========================================

  readonly photos = true;
  readonly images = signal<Record<number, string>>({});

  private filters = new Subject<number>();
  query = '';
  category = '';
  offset = 0;

  // ========================================
  // INFORMACIÓN DEL PAGO
  // ========================================

  method = 'EFECTIVO';
  reference = '';
  verified = false;

  constructor() {
    super();

    this.filters
      .pipe(
        switchMap((ms) =>
          timer(ms).pipe(
            switchMap(() =>
              forkJoin({
                rows: this.api.read$<Item[]>('/pos/catalogo', {
                  q: this.query.trim(),
                  categoria_id: this.category,
                  agotados: false,
                  limit: 24,
                  offset: this.offset,
                }),
                pictures: this.api
                  .read$<{
                    productos: {
                      id: number;
                      imagen_url: string | null;
                    }[];
                  }>('/productos', {
                    busqueda: this.query.trim(),
                    categoria_id: this.category,
                    limit: 24,
                    offset: this.offset,
                  })
                  .pipe(catchError(() => of({ productos: [] }))),
              }),
            ),
            map(({ rows, pictures }) => ({
              rows,
              pictures: pictures.productos,
              error: '',
            })),
            catchError((e) =>
              of({
                rows: [] as Item[],
                pictures: [],
                error: errorMessage(e),
              }),
            ),
          ),
        ),
        takeUntilDestroyed(),
      )
      .subscribe((result) => {
        this.images.update((previous) => ({
          ...previous,
          ...Object.fromEntries(
            result.pictures
              .filter((product) => product.imagen_url?.startsWith('https://'))
              .map((product) => [product.id, product.imagen_url!]),
          ),
        }));

        this.rows.set(result.rows);
        this.loading.set(false);
        this.catalogError.set(result.error);
      });
  }

  ngOnInit() {
    try {
      const raw = sessionStorage.getItem(this.key);
      if (raw) {
        const operation: Intent = JSON.parse(raw);
        if (
          typeof operation.key !== 'string' ||
          !operation.key.trim() ||
          (!operation.body?.compra?.productos?.length && !operation.body?.carrito_id)
        ) {
          throw Error();
        }
        if (operation.body.metodo === 'EFECTIVO') {
          const received = operation.body.efectivo_recibido;
          const quoted = operation.quotedTotal;
          const receivedCents = typeof received === 'string' ? parseTenderCents(received) : null;
          const quotedCents = typeof quoted === 'string' ? parseTenderCents(quoted) : null;
          if (
            receivedCents === null ||
            quotedCents === null ||
            quotedCents <= 0n ||
            receivedCents < quotedCents
          ) {
            throw Error();
          }
        }
        this.pending.set(operation);
      }
    } catch {
      this.blocked.set(true);
    }
    void this.reload();
  }

  async reload() {
    this.filter(0, 0);
    await this.run(async () => {
      const [shift, categories, methods] = await Promise.all([
        this.auth.can('operar_caja')
          ? this.api.get<Shift | null>('/pos/sesiones/activa')
          : null,
        this.api.get<Named[]>('/pos/categorias'),
        this.api.get<Method[]>('/pagos/metodos'),
      ]);

      this.shift.set(shift);
      this.categories.set(categories);
      this.methods.set(
        methods.filter((method) =>
          ['EFECTIVO', 'TARJETA', 'SPEI'].includes(method.codigo),
        ),
      );
      if (!this.methods().some((method) => method.codigo === this.method)) {
        this.method = this.methods()[0]?.codigo ?? '';
      }
    });
  }

  filter(offset = 0, delay = 250) {
    this.offset = Math.max(0, offset);
    this.loading.set(true);
    this.filters.next(delay);
  }

  imageFailed(id: number, url: string) {
    this.images.update((previous) => {
      if (previous[id] !== url) return previous;
      const next = { ...previous };
      delete next[id];
      return next;
    });
  }

  stockStatus(cantidad: number): 'out' | 'low' | 'ok' {
    if (cantidad <= 0) return 'out';
    if (cantidad <= 5) return 'low';
    return 'ok';
  }

  qty(id: number) {
    return this.lines().find((line) => line.p.id === id)?.n ?? 0;
  }

  adjust(product: Item, step: number) {
    if (
      this.pending() ||
      this.busy() ||
      this.paying() ||
      this.heldId() ||
      this.blocked()
    ) {
      return;
    }

    const quantity = this.qty(product.id) + step;
    if (quantity < 0 || quantity > product.cantidad) return;

    this.lines.update((lines) => {
      if (!quantity) return lines.filter((line) => line.p.id !== product.id);
      if (lines.some((line) => line.p.id === product.id)) {
        return lines.map((line) =>
          line.p.id === product.id ? { p: product, n: quantity } : line,
        );
      }
      return [...lines, { p: product, n: quantity }];
    });
  }

  // ========================================
  // CONTROLES ACUMULATIVOS DE EFECTIVO
  // ========================================

  onManualCashInput(raw: string): void {
    this.tender.set(applyManualTender(raw));
  }

  addDenomination(pesos: number): void {
    if (this.busy()) return;
    this.tender.update((state) => addCashDenomination(state, pesos));
  }

  undoDenomination(): void {
    if (this.busy()) return;
    this.tender.update((state) => undoCashDenomination(state));
  }

  clearCash(): void {
    if (this.busy()) return;
    this.tender.set(emptyTenderState());
  }

  applyExactCash(): void {
    if (this.busy()) return;
    this.tender.set(setExactTender(this.total()));
  }

  valid() {
    return (
      !!this.shift() &&
      this.lines().length > 0 &&
      this.methods().some((method) => method.codigo === this.method) &&
      (this.method === 'EFECTIVO'
        ? this.tenderSummary().valid && this.tenderSummary().sufficient
        : this.verified && this.reference.trim().length >= 3)
    );
  }

  hasChange(): boolean {
    const s = this.tenderSummary();
    return s.valid && s.sufficient;
  }

  hasMissingAmount(): boolean {
    const s = this.tenderSummary();
    return s.valid && !s.sufficient && this.total() > 0n;
  }

  missingAmount(): bigint {
    return this.tenderSummary().missingCents;
  }

  changeAmount(): bigint {
    return this.tenderSummary().changeCents;
  }

  lineTotal(product: Item, quantity: number): string {
    return this.currency(cents(product.precio) * BigInt(quantity));
  }

  selectMethod(code: string) {
    if (
      this.busy() ||
      this.pending() ||
      !this.methods().some((method) => method.codigo === code)
    ) {
      return;
    }
    if (this.method !== code) {
      this.method = code;
      this.reference = '';
      this.verified = false;
    }
  }

  methodLabel(code: string): string {
    switch (code) {
      case 'EFECTIVO':
        return 'Efectivo';
      case 'TARJETA':
        return 'Tarjeta';
      case 'SPEI':
        return 'Transferencia';
      default:
        return code;
    }
  }

  canRecover(): boolean {
    const operation = this.pending();
    const user = this.auth.user();
    const shift = this.shift();
    return (
      !this.blocked() &&
      !!user &&
      this.key === 'dg.sale.v32.' + user.id + '.' + user.sucursal_id &&
      this.auth.can('operar_caja') &&
      !!operation &&
      !!shift &&
      shift.id === operation.body.sesion_id
    );
  }

  async charge() {
    if (this.pending() ? !this.canRecover() : this.blocked() || !this.valid()) return;

    await this.run(async () => {
      const cashPayload = formatCentsValue(this.tenderSummary().receivedCents);
      const operation = this.pending() ?? {
        key: crypto.randomUUID(),
        quotedTotal: formatCentsValue(this.total()),
        body: {
          sesion_id: this.shift()!.id,
          ...(this.heldId()
            ? { carrito_id: this.heldId()! }
            : {
                compra: {
                  productos: this.lines().map((line) => ({
                    producto_id: line.p.id,
                    cantidad: line.n,
                  })),
                },
              }),
          metodo: this.method,
          ...(this.method === 'EFECTIVO'
            ? { efectivo_recibido: cashPayload }
            : { referencia: this.reference.trim(), verificado: true }),
        },
      };

      sessionStorage.setItem(this.key, JSON.stringify(operation));
      this.pending.set(operation);

      try {
        const receipt = await this.api.post<Receipt>(
          '/pos/checkout',
          operation.body,
          operation.key,
        );
        sessionStorage.removeItem(this.key);
        this.pending.set(null);
        this.confirmed.set(receipt);
        this.successTimer = setTimeout(() => {
          this.ticket.set(receipt);
          this.confirmed.set(null);
          this.successTimer = null;
        }, 650);
      } catch (error) {
        if (
          error instanceof HttpErrorResponse &&
          ([400, 404, 422].includes(error.status) ||
            (error.status === 409 &&
              !/idempoten|clave/i.test(String(error.error?.detail))))
        ) {
          sessionStorage.removeItem(this.key);
          this.pending.set(null);
          this.paying.set(false);
          this.lines.set([]);
          this.heldId.set(null);
          this.rejected.set(true);
          this.filter(0, 0);
        }
        throw error;
      }
    });
  }

  dismissRejected(): void {
    if (this.successTimer) {
      clearTimeout(this.successTimer);
      this.successTimer = null;
    }
    this.rejected.set(false);
    this.paying.set(false);
  }

  private get cartPath() {
    return '/pos/sesiones/' + this.shift()!.id + '/carritos';
  }

  async loadHeld(offset = 0) {
    if (!this.shift()) return;
    this.heldOffset = Math.max(0, offset);
    this.held.set(
      await this.api.get<Held[]>(this.cartPath, {
        limit: 10,
        offset: this.heldOffset,
      }),
    );
    this.heldVisible.set(true);
  }

  showHeld(offset = 0) {
    return this.run(() => this.loadHeld(offset));
  }

  hold() {
    if (
      !this.shift() ||
      this.heldId() ||
      !this.lines().length ||
      this.pending() ||
      this.blocked() ||
      this.paying()
    ) {
      return;
    }

    return this.run(async () => {
      await this.api.post(this.cartPath, {
        productos: this.lines().map((line) => ({
          producto_id: line.p.id,
          cantidad: line.n,
        })),
      });
      this.lines.set([]);
      this.tender.set(emptyTenderState());
      this.reference = '';
      this.verified = false;
      this.notice.set(
        'Venta pausada correctamente. Puedes atender a otro cliente.',
      );
      await this.loadHeld();
    });
  }

  resume(cart: Held) {
    if (
      !this.shift() ||
      this.lines().length ||
      this.pending() ||
      this.blocked() ||
      this.paying()
    ) {
      return;
    }

    return this.run(async () => {
      const fresh = await this.api.get<Held>(this.cartPath + '/' + cart.id);
      const lines = await Promise.all(
        fresh.contenido.productos.map(async (line) => {
          const product = await this.api.get<
            Item & { imagen_url?: string | null }
          >('/productos/' + line.producto_id);
          const candidates = await this.api.get<Item[]>('/pos/catalogo', {
            q: product.sku,
            agotados: false,
            limit: 100,
          });
          const item = candidates.find(
            (candidate) => candidate.id === line.producto_id,
          );
          if (!item || item.cantidad < line.cantidad) {
            throw Error('Existencias insuficientes para recuperar la venta.');
          }
          if (product.imagen_url?.startsWith('https://')) {
            this.images.update((previous) => ({
              ...previous,
              [product.id]: product.imagen_url!,
            }));
          }
          return { p: item, n: line.cantidad };
        }),
      );

      this.lines.set(lines);
      this.heldId.set(cart.id);
      this.heldVisible.set(false);
      this.tender.set(emptyTenderState());
      this.reference = '';
      this.verified = false;
      this.notice.set(
        'Venta recuperada con los precios y existencias actuales.',
      );
    });
  }

  discard(cart: Held) {
    if (!this.shift() || this.pending() || cart.id === this.heldId()) return;

    return this.run(async () => {
      const confirmed = await this.dialogs.run(
        'Descartar venta pausada',
        'Se descartará la venta #' +
          cart.id +
          '. Esta acción no se puede deshacer.',
        async () => {
          await this.api.remove(this.cartPath + '/' + cart.id);
        },
      );
      if (confirmed) {
        await this.loadHeld();
        this.notice.set('Venta descartada correctamente.');
      }
    });
  }

  release() {
    if (this.busy() || this.pending() || this.paying() || !this.heldId()) {
      return;
    }
    this.heldId.set(null);
    this.lines.set([]);
    this.tender.set(emptyTenderState());
    this.reference = '';
    this.verified = false;
    this.notice.set('La venta sigue pausada. Puedes recuperarla más tarde.');
  }

  next() {
    if (this.busy() || this.pending() || this.blocked()) return;
    this.heldId.set(null);
    this.heldVisible.set(false);
    this.notice.set('');
    this.ticket.set(null);
    this.lines.set([]);
    this.tender.set(emptyTenderState());
    this.reference = '';
    this.verified = false;
    this.paying.set(false);
    void this.reload();
  }

  print() {
    if (!this.ticket()) return;
    return this.run(async () =>
      printTicketHtml(
        await this.api.html('/tickets/' + this.ticket()!.id + '/imprimir'),
      ),
    );
  }
}
