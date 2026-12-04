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
})
export class RegisterPage extends StorePage {
  // Estado de la caja y catálogo

  readonly shift = signal<Shift | null>(null);
  readonly rows = signal<Item[]>([]);
  readonly categories = signal<Named[]>([]);
  readonly methods = signal<Method[]>([]);

  // Productos de la venta actual

  readonly lines = signal<{ p: Item; n: number }[]>([]);

  // Cálculos monetarios con BigInt

  readonly total = computed(() =>
    this.lines().reduce(
      (sum, l) => sum + cents(l.p.precio) * BigInt(l.n),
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

  // Estado del proceso de venta

  readonly pending = signal<Intent | null>(null);
  readonly ticket = signal<Receipt | null>(null);
  readonly paying = signal(false);
  readonly loading = signal(true);
  readonly catalogError = signal('');
  readonly blocked = signal(false);

  // Clave de recuperación por empleado y sucursal

  readonly key =
    'dg.sale.v32.' +
    this.auth.user()!.id +
    '.' +
    this.auth.user()!.sucursal_id;

  // Carritos en espera

  readonly held = signal<Held[]>([]);
  readonly heldId = signal<number | null>(null);
  readonly heldVisible = signal(false);

  heldOffset = 0;

  // Fotografías de productos

  photos = false;

  readonly images = signal<Record<number, string>>({});

  // Filtros del catálogo

  private filters = new Subject<number>();

  query = '';
  category = '';
  offset = 0;

  // Información del pago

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

                pictures: this.photos
                  ? this.api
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
                      )
                  : of({ productos: [] }),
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
      .subscribe((r) => {
        this.images.set(
          Object.fromEntries(
            r.pictures
              .filter((p) =>
                p.imagen_url?.startsWith('https://'),
              )
              .map((p) => [p.id, p.imagen_url!]),
          ),
        );

        this.rows.set(r.rows);
        this.loading.set(false);
        this.catalogError.set(r.error);
      });
  }

  // Inicialización

  ngOnInit() {
    try {
      const raw = sessionStorage.getItem(this.key);

      if (raw) {
        const op: Intent = JSON.parse(raw);

        if (
          !op.key ||
          (
            !op.body?.compra?.productos?.length &&
            !op.body?.carrito_id
          )
        ) {
          throw Error();
        }

        this.pending.set(op);
      }
    } catch {
      this.blocked.set(true);
    }

    void this.reload();
  }

  // Cargar información de la sucursal

  async reload() {
    this.filter(0, 0);

    await this.run(async () => {
      const [s, c, m] = await Promise.all([
        this.auth.can('operar_caja')
          ? this.api.get<Shift | null>(
              '/pos/sesiones/activa',
            )
          : null,

        this.api.get<Named[]>('/pos/categorias'),

        this.api.get<Method[]>('/pagos/metodos'),
      ]);

      this.shift.set(s);
      this.categories.set(c);

      this.methods.set(
        m.filter((x) =>
          ['EFECTIVO', 'TARJETA', 'SPEI'].includes(
            x.codigo,
          ),
        ),
      );

      if (
        !this.methods().some(
          (x) => x.codigo === this.method,
        )
      ) {
        this.method = this.methods()[0]?.codigo ?? '';
      }
    });
  }

  // Buscar y filtrar productos

  filter(offset = 0, delay = 250) {
    this.offset = offset;
    this.loading.set(true);
    this.filters.next(delay);
  }

  // Obtener cantidad de un producto en el carrito

  qty(id: number) {
    return (
      this.lines().find((x) => x.p.id === id)?.n ?? 0
    );
  }

  // Agregar, quitar o eliminar productos

  adjust(p: Item, step: number) {
    if (
      this.pending() ||
      this.busy() ||
      this.paying() ||
      this.heldId()
    ) {
      return;
    }

    const n = this.qty(p.id) + step;

    if (n < 0 || n > p.cantidad) {
      return;
    }

    this.lines.set([
      ...this.lines().filter((x) => x.p.id !== p.id),
      ...(n ? [{ p, n }] : []),
    ]);
  }

  // Validar que la venta pueda cobrarse

  valid() {
    return (
      !!this.shift() &&
      this.lines().length > 0 &&
      this.methods().some(
        (m) => m.codigo === this.method,
      ) &&
      (
        this.method === 'EFECTIVO'
          ? (this.change() ?? -1n) >= 0n
          : this.verified &&
            this.reference.trim().length >= 3
      )
    );
  }

  // Verificar si existe cambio válido

  hasChange(): boolean {
    const value = this.change();

    return value !== null && value >= 0n;
  }

  // Verificar si falta dinero para completar el pago
  // Evita utilizar literales BigInt dentro del HTML

  hasMissingAmount(): boolean {
    const value = this.change();

    return value !== null && value < 0n;
  }

  // Obtener el importe faltante

  missingAmount(): bigint {
    const value = this.change();

    return value !== null && value < 0n
      ? -value
      : 0n;
  }

  // Obtener el importe exacto de la venta

  exactAmount(): string {
    const total = this.total();

    const pesos = total / 100n;

    const centavos = (total % 100n)
      .toString()
      .padStart(2, '0');

    return `${pesos}.${centavos}`;
  }

  // Calcular subtotal de cada producto

  lineTotal(p: Item, quantity: number): string {
    return this.currency(
      cents(p.precio) * BigInt(quantity),
    );
  }

  // Validar cantidades rápidas de efectivo
  // Compatible con $100, $200, $500 y $1000

  canUseAmount(amount: number): boolean {
    return BigInt(amount) * 100n >= this.total();
  }

  // Seleccionar método de pago

  selectMethod(code: string) {
    if (
      this.busy() ||
      this.pending() ||
      !this.methods().some((m) => m.codigo === code)
    ) {
      return;
    }

    if (this.method !== code) {
      this.method = code;
      this.reference = '';
      this.verified = false;
    }
  }

  // Procesar o recuperar un cobro

  async charge() {
    if (
      this.blocked() ||
      (!this.pending() && !this.valid())
    ) {
      return;
    }

    await this.run(async () => {
      const op = this.pending() ?? {
        key: crypto.randomUUID(),

        body: {
          sesion_id: this.shift()!.id,

          ...(this.heldId()
            ? {
                carrito_id: this.heldId()!,
              }
            : {
                compra: {
                  productos: this.lines().map((x) => ({
                    producto_id: x.p.id,
                    cantidad: x.n,
                  })),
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

      // Guardar la operación antes de enviarla
      // para prevenir cobros duplicados.

      sessionStorage.setItem(
        this.key,
        JSON.stringify(op),
      );

      this.pending.set(op);

      try {
        const r = await this.api.post<Receipt>(
          '/pos/checkout',
          op.body,
          op.key,
        );

        this.ticket.set(r);

        sessionStorage.removeItem(this.key);

        this.pending.set(null);
      } catch (e) {
        if (
          e instanceof HttpErrorResponse &&
          (
            [400, 404, 422].includes(e.status) ||
            (
              e.status === 409 &&
              !/idempoten|clave/i.test(
                String(e.error?.detail),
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

        throw e;
      }
    });
  }

  // Ruta de carritos en espera

  private get cartPath() {
    return (
      '/pos/sesiones/' +
      this.shift()!.id +
      '/carritos'
    );
  }

  // Cargar carritos en espera

  async loadHeld(offset = 0) {
    this.heldOffset = offset;

    this.held.set(
      await this.api.get<Held[]>(this.cartPath, {
        limit: 10,
        offset,
      }),
    );

    this.heldVisible.set(true);
  }

  // Mostrar carritos en espera

  showHeld(offset = 0) {
    return this.run(() => this.loadHeld(offset));
  }

  // Guardar la venta actual en espera

  hold() {
    if (
      !this.shift() ||
      this.heldId() ||
      !this.lines().length
    ) {
      return;
    }

    return this.run(async () => {
      await this.api.post(this.cartPath, {
        productos: this.lines().map((l) => ({
          producto_id: l.p.id,
          cantidad: l.n,
        })),
      });

      this.lines.set([]);

      this.notice.set(
        'Carrito en espera. Puedes iniciar otra venta.',
      );

      await this.loadHeld();
    });
  }

  // Recuperar un carrito

  resume(cart: Held) {
    if (this.lines().length || this.pending()) {
      return;
    }

    return this.run(async () => {
      const fresh = await this.api.get<Held>(
        this.cartPath + '/' + cart.id,
      );

      const lines = await Promise.all(
        fresh.contenido.productos.map(async (l) => {
          const product = await this.api.get<Item>(
            '/productos/' + l.producto_id,
          );

          const candidates = await this.api.get<Item[]>(
            '/pos/catalogo',
            {
              q: product.sku,
              agotados: false,
              limit: 100,
            },
          );

          const item = candidates.find(
            (x) => x.id === l.producto_id,
          );

          if (!item || item.cantidad < l.cantidad) {
            throw Error(
              'Existencias insuficientes para recuperar el carrito.',
            );
          }

          return {
            p: item,
            n: l.cantidad,
          };
        }),
      );

      this.lines.set(lines);
      this.heldId.set(cart.id);
      this.heldVisible.set(false);

      this.notice.set(
        'Carrito recuperado con precios actuales.',
      );
    });
  }

  // Descartar carrito en espera

  discard(cart: Held) {
    return this.run(async () => {
      const ok = await this.dialogs.run(
        'Descartar carrito',
        'Se descartará el carrito #' + cart.id,

        async () => {
          await this.api.remove(
            this.cartPath + '/' + cart.id,
          );
        },
      );

      if (ok) {
        await this.loadHeld();
      }
    });
  }

  // Volver a dejar un carrito en espera

  release() {
    this.heldId.set(null);
    this.lines.set([]);

    this.notice.set(
      'El carrito sigue en espera.',
    );
  }

  // Iniciar una nueva venta

  next() {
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

  // Imprimir ticket

  print() {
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