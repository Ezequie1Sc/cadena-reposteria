import { Component, ElementRef, ViewEncapsulation, computed, signal, viewChild } from '@angular/core';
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
import { posIcons } from '../../shared/components/icon/pos-icons';
import { EmptyState, Skeleton } from '../../shared/components/feedback/feedback';
import { NavIcon } from '../../shared/components/icon/icon';
import { DgAlert } from '../../shared/ui/alert';
import { DgBadge } from '../../shared/ui/badge';
import { DgButton } from '../../shared/ui/button';
import { DgControl, DgField } from '../../shared/ui/forms/field';
import { DgPagination } from '../../shared/ui/pagination';
import { PosStepperComponent } from '../../shared/ui/pos-stepper';

interface Basket {
  cliente_id?: number;
  productos: {
    producto_id: number;
    cantidad: number;
  }[];
}

interface Charge {
  sesion_id: number;
  compra?: Basket;
  carrito_id?: number;
  edicion?: Basket;
  total_esperado?: string;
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

interface PauseIntent {
  key: string;
  previous: number | null;
  body: Basket;
}

interface CartDetail extends Held {
  catalogo: Item[];
  cliente: Named | null;
}

interface Held {
  estado: string;
  id: number;
  contenido: Basket;
}

@Component({
  imports: [
    FormsModule,
    RouterLink,
    AnimatedNumber,
    NavIcon,
    EmptyState,
    Skeleton,
    DgAlert,
    DgBadge,
    DgButton,
    DgControl,
    DgField,
    DgPagination,
    PosStepperComponent,
  ],
  templateUrl: './register.html',
  styleUrls: ['../../../styles/design-system.css', './register.css'],
  encapsulation: ViewEncapsulation.None,
})
export class RegisterPage extends StorePage {
  readonly denominations = CASH_DENOMINATIONS;

  // ========================================
  // PRESENTACIÓN
  // ========================================

  readonly icons = posIcons;
  readonly referenceIssues = {
    required: 'Escribe la referencia del pago.',
    pattern: 'La referencia debe tener al menos 3 caracteres.',
  };
  /** Ya terminó la primera consulta de turno, categorías y métodos. */
  readonly ready = signal(false);
  private readonly cartTitle = viewChild<ElementRef<HTMLElement>>('cart');

  /** Vista visible. Conserva la prioridad de cada situación del cobro. */
  readonly stage = computed(() =>
    this.rejected()
      ? 'rejected'
      : this.confirmed()
        ? 'confirmed'
        : this.ticket()
          ? 'ticket'
          : this.pending()
            ? 'pending'
            : this.saving()
              ? 'saving'
              : this.paying()
                ? 'payment'
                : 'sale',
  );

  goToCart() {
    const title = this.cartTitle()?.nativeElement;
    title?.closest('aside')?.scrollIntoView({ block: 'start' });
    title?.focus({ preventScroll: true });
  }

  methodIcon(code: string) {
    return code === 'EFECTIVO' ? posIcons.cash : code === 'SPEI' ? posIcons.transfer : 'payment';
  }

  /** Explica qué falta para habilitar el cobro. */
  chargeHint(): string {
    if (this.busy() || this.valid()) return '';
    if (!this.shift()) return 'Abre un turno de caja para cobrar.';
    if (this.method === 'EFECTIVO') {
      if (!this.tenderSummary().valid) return 'Corrige el efectivo recibido.';
      return 'Falta efectivo por ' + this.currency(this.missingAmount()) + '.';
    }
    if (this.reference.trim().length < 3) return 'Falta la referencia del pago.';
    return this.verified ? '' : 'Confirma que recibiste el pago.';
  }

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
  readonly saving = signal<PauseIntent | null>(null);
  readonly customer = signal<Named | null>(null);
  readonly customerMissing = signal(false);
  readonly matches = signal<Named[]>([]);
  readonly searching = signal(false);
  readonly searchError = signal('');
  readonly customerTerm = signal('');
  private customerSearch = new Subject<string>();
  readonly cartInvalid = computed(() =>
    !this.lines().length || this.customerMissing() ||
    this.lines().some(({ p, n }) => n > p.cantidad),
  );

  search(term: string) {
    this.customerTerm.set(term);
    this.matches.set([]);
    this.searchError.set('');
    this.searching.set(term.trim().length >= 2);
    this.customerSearch.next(term.trim());
  }

  selectCustomer(person: Named | null) {
    this.customer.set(person);
    this.customerMissing.set(false);
    this.search('');
  }

  private basket(): Basket {
    const customer = this.customer();
    return {
      productos: this.lines().map(({ p, n }) => ({ producto_id: p.id, cantidad: n })),
      ...(customer ? { cliente_id: customer.id } : {}),
    };
  }

  private resetTender() {
    this.tender.set(emptyTenderState());
    this.reference = '';
    this.verified = false;
  }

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

    this.customerSearch.pipe(
      switchMap((q) => {
        const shift = this.shift();
        if (q.length < 2 || !shift) return of({ items: [] as Named[], error: '' });
        return timer(250).pipe(
          switchMap(() => this.api.read$<Named[]>('/pos/sesiones/' + shift.id + '/clientes', { q })),
          map((items) => ({ items, error: '' })),
          catchError((e) => of({ items: [] as Named[], error: errorMessage(e) })),
        );
      }),
      takeUntilDestroyed(),
    ).subscribe(({ items, error }) => {
      this.matches.set(items);
      this.searchError.set(error);
      this.searching.set(false);
    });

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
    void this.reload().finally(() => this.ready.set(true));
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
      if (shift && !this.pending()) {
        try {
          const raw = sessionStorage.getItem(this.pauseKey);
          if (raw) {
            const pause: PauseIntent = JSON.parse(raw);
            if (!pause.key || !pause.body?.productos?.length ||
                (pause.previous !== null && !Number.isSafeInteger(pause.previous))) throw Error();
            this.saving.set(pause);
          }
        } catch {
          this.blocked.set(true);
        }
      }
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
      this.saving() ||
      this.blocked()
    ) {
      return;
    }

    const quantity = this.qty(product.id) + step;
    if (quantity < 0 || (step > 0 && quantity > product.cantidad)) return;
    if (this.qty(product.id) === 0 && this.lines().length >= 100) {
      this.error.set('La venta admite hasta 100 productos distintos.');
      return;
    }
    this.resetTender();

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
      !this.cartInvalid() && !this.saving() &&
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
    if (this.confirmed() || this.ticket() || this.saving()) return;
    if (this.pending() ? !this.canRecover() : this.blocked() || !this.valid()) return;

    await this.run(async () => {
      const cashPayload = formatCentsValue(this.tenderSummary().receivedCents);
      const operation = this.pending() ?? {
        key: crypto.randomUUID(),
        quotedTotal: formatCentsValue(this.total()),
        body: {
          sesion_id: this.shift()!.id,
          ...(this.heldId()
            ? { carrito_id: this.heldId()!, edicion: this.basket(),
                total_esperado: formatCentsValue(this.total()) }
            : { compra: this.basket() }),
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
        this.held.set([]);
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
          this.selectCustomer(null);
          this.resetTender();
          this.held.set([]);
          this.heldVisible.set(false);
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

  private get pauseKey() {
    return this.key + '.pause.' + this.shift()!.id;
  }

  hold() {
    if (!this.shift() || this.pending() || this.blocked() || this.paying() ||
        (!this.saving() && this.cartInvalid())) return;

    return this.run(async () => {
      const intent = this.saving() ?? {
        key: crypto.randomUUID(), previous: this.heldId(), body: this.basket(),
      };
      sessionStorage.setItem(this.pauseKey, JSON.stringify(intent));
      this.saving.set(intent);
      const path = this.cartPath + (intent.previous ? '/' + intent.previous + '/pausar' : '');
      let saved: Held;
      try {
        saved = await this.api.post<Held>(path, intent.body, intent.key);
      } catch (error) {
        if (error instanceof HttpErrorResponse &&
            [400, 404, 409, 422].includes(error.status) &&
            !/idempoten|clave/i.test(String(error.error?.detail))) {
          sessionStorage.removeItem(this.pauseKey);
          this.saving.set(null);
        }
        throw error;
      }
      sessionStorage.removeItem(this.pauseKey);
      this.saving.set(null);
      this.heldId.set(null);
      this.lines.set([]);
      this.selectCustomer(null);
      this.resetTender();
      this.notice.set(saved.estado === 'EN_ESPERA'
        ? 'Venta pausada correctamente. Puedes atender a otro cliente.'
        : 'Esta venta ya no está en espera. Consulta las ventas de caja.');
      await this.loadHeld();
    });
  }

  resume(cart: Held) {
    if (!this.shift() || this.lines().length || this.heldId() || this.saving() ||
        this.pending() || this.blocked() || this.paying()) return;

    return this.run(async () => {
      const fresh = await this.api.get<CartDetail>(this.cartPath + '/' + cart.id);
      const items = new Map(fresh.catalogo.map((item) => [item.id, item]));
      const lines = fresh.contenido.productos.map(({ producto_id, cantidad }) => ({
        p: items.get(producto_id) ?? {
          id: producto_id, nombre: 'Producto no disponible #' + producto_id,
          cantidad: 0, precio: '0', sku: '', categoria_id: 0,
        },
        n: cantidad,
      }));
      this.selectCustomer(fresh.cliente);
      this.customerMissing.set(!!fresh.contenido.cliente_id && !fresh.cliente);
      this.lines.set(lines);
      this.heldId.set(cart.id);
      this.heldVisible.set(false);
      this.resetTender();
      this.notice.set('Venta recuperada con los precios y existencias actuales.');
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
        'Descartar venta',
        true,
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
    this.selectCustomer(null);
    this.heldId.set(null);
    this.lines.set([]);
    this.resetTender();
    this.notice.set('La venta original sigue pausada sin cambios.');
  }

  next() {
    if (this.busy() || this.pending() || this.blocked()) return;
    this.selectCustomer(null);
    this.heldId.set(null);
    this.heldVisible.set(false);
    this.notice.set('');
    this.ticket.set(null);
    this.lines.set([]);
    this.resetTender();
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
