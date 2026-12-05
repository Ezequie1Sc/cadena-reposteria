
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

import { printTicketHtml } from '../commerce/print-ticket';
import { Item, Named, Shift, StorePage } from './common';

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
}

interface Held {
  id: number;
  contenido: Basket;
}

@Component({
  imports: [FormsModule, RouterLink],
  templateUrl: './register.html',
  styleUrl: './register.css',
})
export class RegisterPage extends StorePage {

  // ========================================
  // ESTADO DEL CATÁLOGO Y CAJA
  // ========================================

  readonly shift = signal<Shift | null>(null);
  readonly rows = signal<Item[]>([]);
  readonly categories = signal<Named[]>([]);
  readonly methods = signal<Method[]>([]);

  readonly lines = signal<{ p: Item; n: number }[]>([]);

  readonly itemCount = computed(() =>
    this.lines().reduce(
      (sum, line) => sum + line.n,
      0,
    ),
  );

  // ========================================
  // CÁLCULOS MONETARIOS
  // ========================================

  readonly total = computed(() =>
    this.lines().reduce(
      (sum, line) =>
        sum + cents(line.p.precio) * BigInt(line.n),
      0n,
    ),
  );

  readonly currency = currency;

  readonly received = signal('');

  readonly change = computed(() =>
    /^\d{1,10}(\.\d{1,2})?$/.test(this.received())
      ? cents(this.received()) - this.total()
      : null,
  );

  // ========================================
  // ESTADO DE LA OPERACIÓN
  // ========================================

  readonly pending = signal<Intent | null>(null);
  readonly ticket = signal<Receipt | null>(null);
  readonly paying = signal(false);
  readonly loading = signal(true);
  readonly catalogError = signal('');
  readonly blocked = signal(false);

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
  // FOTOGRAFÍAS
  // ========================================

  readonly photos = true;

  readonly images = signal<Record<number, string>>({});

  // ========================================
  // FILTROS
  // ========================================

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

  // ========================================
  // CONSTRUCTOR
  // ========================================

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
                  .pipe(
                    catchError(() =>
                      of({ productos: [] }),
                    ),
                  ),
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

        // Conserva las imágenes previamente cargadas
        // para que no desaparezcan del carrito al filtrar.

        this.images.update((previous) => ({
          ...previous,
          ...Object.fromEntries(
            result.pictures
              .filter((product) =>
                product.imagen_url?.startsWith('https://'),
              )
              .map((product) => [
                product.id,
                product.imagen_url!,
              ]),
          ),
        }));

        this.rows.set(result.rows);
        this.loading.set(false);
        this.catalogError.set(result.error);
      });
  }

  // ========================================
  // INICIALIZACIÓN
  // ========================================

  ngOnInit() {
    try {
      const raw = sessionStorage.getItem(this.key);

      if (raw) {
        const operation: Intent = JSON.parse(raw);

        if (
          !operation.key ||
          (
            !operation.body?.compra?.productos?.length &&
            !operation.body?.carrito_id
          )
        ) {
          throw Error();
        }

        this.pending.set(operation);
      }

    } catch {
      this.blocked.set(true);
    }

    void this.reload();
  }

  // ========================================
  // CARGAR INFORMACIÓN DE LA SUCURSAL
  // ========================================

  async reload() {
    this.filter(0, 0);

    await this.run(async () => {
      const [shift, categories, methods] =
        await Promise.all([
          this.auth.can('operar_caja')
            ? this.api.get<Shift | null>(
                '/pos/sesiones/activa',
              )
            : null,

          this.api.get<Named[]>('/pos/categorias'),

          this.api.get<Method[]>('/pagos/metodos'),
        ]);

      this.shift.set(shift);
      this.categories.set(categories);

      this.methods.set(
        methods.filter((method) =>
          ['EFECTIVO', 'TARJETA', 'SPEI'].includes(
            method.codigo,
          ),
        ),
      );

      if (
        !this.methods().some(
          (method) => method.codigo === this.method,
        )
      ) {
        this.method = this.methods()[0]?.codigo ?? '';
      }
    });
  }

  // ========================================
  // BÚSQUEDA Y FILTROS
  // ========================================

  filter(offset = 0, delay = 250) {
    this.offset = Math.max(0, offset);
    this.loading.set(true);
    this.filters.next(delay);
  }

  // ========================================
  // CONTROL DE IMÁGENES
  // ========================================

  imageFailed(id: number, url: string) {
    this.images.update((previous) => {
      if (previous[id] !== url) {
        return previous;
      }

      const next = { ...previous };

      delete next[id];

      return next;
    });
  }

  // ========================================
  // CANTIDAD DE PRODUCTOS
  // ========================================

  qty(id: number) {
    return (
      this.lines().find(
        (line) => line.p.id === id,
      )?.n ?? 0
    );
  }

  // ========================================
  // AGREGAR, QUITAR Y ELIMINAR
  // ========================================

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

    if (
      quantity < 0 ||
      quantity > product.cantidad
    ) {
      return;
    }

    this.lines.update((lines) => {

      if (!quantity) {
        return lines.filter(
          (line) => line.p.id !== product.id,
        );
      }

      if (
        lines.some(
          (line) => line.p.id === product.id,
        )
      ) {
        return lines.map((line) =>
          line.p.id === product.id
            ? { p: product, n: quantity }
            : line,
        );
      }

      return [
        ...lines,
        {
          p: product,
          n: quantity,
        },
      ];
    });
  }

  // ========================================
  // VALIDAR EL COBRO
  // ========================================

  valid() {
    return (
      !!this.shift() &&
      this.lines().length > 0 &&
      this.methods().some(
        (method) => method.codigo === this.method,
      ) &&
      (
        this.method === 'EFECTIVO'
          ? (this.change() ?? -1n) >= 0n
          : this.verified &&
            this.reference.trim().length >= 3
      )
    );
  }

  // ========================================
  // CAMBIO E IMPORTE FALTANTE
  // ========================================

  hasChange(): boolean {
    const value = this.change();

    return value !== null && value >= 0n;
  }

  hasMissingAmount(): boolean {
    const value = this.change();

    return value !== null && value < 0n;
  }

  missingAmount(): bigint {
    const value = this.change();

    return value !== null && value < 0n
      ? -value
      : 0n;
  }

  // ========================================
  // IMPORTE EXACTO
  // ========================================

  exactAmount(): string {
    const total = this.total();

    const pesos = total / 100n;

    const centavos = (total % 100n)
      .toString()
      .padStart(2, '0');

    return `${pesos}.${centavos}`;
  }

  // ========================================
  // SUBTOTAL POR PRODUCTO
  // ========================================

  lineTotal(product: Item, quantity: number): string {
    return this.currency(
      cents(product.precio) * BigInt(quantity),
    );
  }

  // ========================================
  // IMPORTES RÁPIDOS
  // ========================================

  canUseAmount(amount: number): boolean {
    return BigInt(amount) * 100n >= this.total();
  }

  // ========================================
  // SELECCIONAR MÉTODO DE PAGO
  // ========================================

  selectMethod(code: string) {
    if (
      this.busy() ||
      this.pending() ||
      !this.methods().some(
        (method) => method.codigo === code,
      )
    ) {
      return;
    }

    if (this.method !== code) {
      this.method = code;
      this.reference = '';
      this.verified = false;
    }
  }

  // ========================================
  // PROCESAR O RECUPERAR COBRO
  // ========================================

  async charge() {
    if (
      this.blocked() ||
      (!this.pending() && !this.valid())
    ) {
      return;
    }

    await this.run(async () => {

      const operation = this.pending() ?? {
        key: crypto.randomUUID(),

        body: {
          sesion_id: this.shift()!.id,

          ...(this.heldId()
            ? {
                carrito_id: this.heldId()!,
              }
            : {
                compra: {
                  productos: this.lines().map(
                    (line) => ({
                      producto_id: line.p.id,
                      cantidad: line.n,
                    }),
                  ),
                },
              }),

          metodo: this.method,

          ...(this.method === 'EFECTIVO'
            ? {
                efectivo_recibido: this.received(),
              }
            : {
                referencia: this.reference.trim(),
                verificado: true,
              }),
        },
      };

      // Persistir la operación antes de enviarla.
      // Se conserva la protección contra cobros duplicados.

      sessionStorage.setItem(
        this.key,
        JSON.stringify(operation),
      );

      this.pending.set(operation);

      try {
        const receipt = await this.api.post<Receipt>(
          '/pos/checkout',
          operation.body,
          operation.key,
        );

        this.ticket.set(receipt);

        sessionStorage.removeItem(this.key);

        this.pending.set(null);

      } catch (error) {

        if (
          error instanceof HttpErrorResponse &&
          (
            [400, 404, 422].includes(error.status) ||
            (
              error.status === 409 &&
              !/idempoten|clave/i.test(
                String(error.error?.detail),
              )
            )
          )
        ) {
          sessionStorage.removeItem(this.key);

          this.pending.set(null);
          this.paying.set(false);
          this.lines.set([]);
          this.heldId.set(null);

          this.filter(0, 0);
        }

        throw error;
      }
    });
  }

  // ========================================
  // RUTA DE VENTAS PAUSADAS
  // ========================================

  private get cartPath() {
    return (
      '/pos/sesiones/' +
      this.shift()!.id +
      '/carritos'
    );
  }

  // ========================================
  // CARGAR VENTAS PAUSADAS
  // ========================================

  async loadHeld(offset = 0) {
    if (!this.shift()) {
      return;
    }

    this.heldOffset = Math.max(0, offset);

    this.held.set(
      await this.api.get<Held[]>(
        this.cartPath,
        {
          limit: 10,
          offset: this.heldOffset,
        },
      ),
    );

    this.heldVisible.set(true);
  }

  // ========================================
  // MOSTRAR VENTAS PAUSADAS
  // ========================================

  showHeld(offset = 0) {
    return this.run(
      () => this.loadHeld(offset),
    );
  }

  // ========================================
  // PAUSAR VENTA ACTUAL
  // ========================================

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

      await this.api.post(
        this.cartPath,
        {
          productos: this.lines().map(
            (line) => ({
              producto_id: line.p.id,
              cantidad: line.n,
            }),
          ),
        },
      );

      this.lines.set([]);
      this.received.set('');
      this.reference = '';
      this.verified = false;

      this.notice.set(
        'Venta pausada correctamente. Puedes atender a otro cliente.',
      );

      await this.loadHeld();
    });
  }

  // ========================================
  // RECUPERAR VENTA PAUSADA
  // ========================================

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

      const fresh = await this.api.get<Held>(
        this.cartPath + '/' + cart.id,
      );

      const lines = await Promise.all(
        fresh.contenido.productos.map(
          async (line) => {

            const product = await this.api.get<
              Item & {
                imagen_url?: string | null;
              }
            >(
              '/productos/' + line.producto_id,
            );

            const candidates =
              await this.api.get<Item[]>(
                '/pos/catalogo',
                {
                  q: product.sku,
                  agotados: false,
                  limit: 100,
                },
              );

            const item = candidates.find(
              (candidate) =>
                candidate.id === line.producto_id,
            );

            if (
              !item ||
              item.cantidad < line.cantidad
            ) {
              throw Error(
                'Existencias insuficientes para recuperar la venta.',
              );
            }

            if (
              product.imagen_url?.startsWith('https://')
            ) {
              this.images.update((previous) => ({
                ...previous,
                [product.id]: product.imagen_url!,
              }));
            }

            return {
              p: item,
              n: line.cantidad,
            };
          },
        ),
      );

      this.lines.set(lines);
      this.heldId.set(cart.id);
      this.heldVisible.set(false);

      this.received.set('');
      this.reference = '';
      this.verified = false;

      this.notice.set(
        'Venta recuperada con los precios y existencias actuales.',
      );
    });
  }

  // ========================================
  // DESCARTAR VENTA PAUSADA
  // ========================================

  discard(cart: Held) {
    if (
      !this.shift() ||
      this.pending() ||
      cart.id === this.heldId()
    ) {
      return;
    }

    return this.run(async () => {

      const confirmed = await this.dialogs.run(
        'Descartar venta pausada',

        'Se descartará la venta #' +
          cart.id +
          '. Esta acción no se puede deshacer.',

        async () => {
          await this.api.remove(
            this.cartPath + '/' + cart.id,
          );
        },
      );

      if (confirmed) {
        await this.loadHeld();

        this.notice.set(
          'Venta descartada correctamente.',
        );
      }
    });
  }

  // ========================================
  // VOLVER A PAUSAR UNA VENTA RECUPERADA
  // ========================================

  release() {
    if (
      this.busy() ||
      this.pending() ||
      this.paying() ||
      !this.heldId()
    ) {
      return;
    }

    this.heldId.set(null);
    this.lines.set([]);

    this.received.set('');
    this.reference = '';
    this.verified = false;

    this.notice.set(
      'La venta sigue pausada. Puedes recuperarla más tarde.',
    );
  }

  // ========================================
  // INICIAR NUEVA VENTA
  // ========================================

  next() {
    if (
      this.busy() ||
      this.pending() ||
      this.blocked()
    ) {
      return;
    }

    this.heldId.set(null);
    this.heldVisible.set(false);

    this.notice.set('');

    this.ticket.set(null);
    this.lines.set([]);
    this.received.set('');

    this.reference = '';
    this.verified = false;

    this.paying.set(false);

    void this.reload();
  }

  // ========================================
  // IMPRIMIR TICKET
  // ========================================

  print() {
    if (!this.ticket()) {
      return;
    }

    return this.run(async () =>
      printTicketHtml(
        await this.api.html(
          '/tickets/' +
            this.ticket()!.id +
            '/imprimir',
        ),
      ),
    );
  }
}
