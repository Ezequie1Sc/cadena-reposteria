import { HttpErrorResponse } from '@angular/common/http';
import { reportZone } from '../../core/config/api-config';
import { RefundPage } from '../store/refund';
import { EmptyState, Skeleton } from '../../shared/components/feedback/feedback';
import {
  Component,
  ViewEncapsulation,
  computed,
  DestroyRef,
  effect,
  inject,
  signal,
  untracked,
  viewChild,
} from '@angular/core';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import { FormsModule, NgForm } from '@angular/forms';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { combineLatest } from 'rxjs';
import { AuthService } from '../../core/auth/auth';
import { errorMessage } from '../../core/http/api';
import { ToastService } from '../../shared/services/toast.service';
import { DialogService } from '../../shared/services/dialog';
import { Task, tasks, transition } from './actions';
import { ActionDialog } from './action-dialog';
import { CommercialApi, initialFilters, pageSize } from './commerce-api';
import {
  Entry,
  EventEntry,
  MercadoPagoEvent,
  Method,
  Resource,
  amount,
  dateLabel,
  human,
  modules,
  nameOf,
  orderNext,
  stateOf,
} from './models';
import { printTicketHtml } from './print-ticket';
import { NavIcon } from '../../shared/components/icon/icon';
import { AlertTone, DgAlert } from '../../shared/ui/alert';
import { DgBadge } from '../../shared/ui/badge';
import { DgButton } from '../../shared/ui/button';
import { DgControl, DgField } from '../../shared/ui/forms/field';
import { DgForm } from '../../shared/ui/forms/form';
import { clearServerIssues } from '../../shared/ui/forms/server-issues';
import { DgModal } from '../../shared/ui/modal';
import { DgPagination } from '../../shared/ui/pagination';
import {
  choiceLabel,
  factGroups,
  paymentNotice,
  stateTone,
  totals,
  wideFact,
} from './commerce-view';

/** Resultado de la última operación, para mostrarlo dentro del detalle que la originó. */
const outcome = signal<{
  resource: Resource;
  id: number;
  tone: AlertTone;
  title: string;
  text: string;
} | null>(null);

const routeNames: Record<Resource, string> = {
  ventas: 'sales',
  pedidos: 'orders',
  pagos: 'payments',
  tickets: 'tickets',
  facturas: 'invoices',
};

@Component({
  selector: 'app-commerce',
  imports: [
    RefundPage,
    EmptyState,
    Skeleton,
    FormsModule,
    RouterLink,
    ActionDialog,
    NavIcon,
    DgAlert,
    DgBadge,
    DgButton,
    DgControl,
    DgField,
    DgForm,
    DgModal,
    DgPagination,
  ],
  templateUrl: './commerce.html',
  // La biblioteca visual se carga con este módulo diferido y no pesa en el arranque.
  styleUrls: [
    '../../../styles/design-system.css',
    '../admin/catalog/catalog.css',
    './commerce.css',
  ],
  encapsulation: ViewEncapsulation.None,
})
export class CommercePage {
  private readonly dialogs = inject(DialogService);
  private readonly router = inject(Router);
  private readonly route = inject(ActivatedRoute);
  private readonly destroy = inject(DestroyRef);
  private readonly service = inject(CommercialApi);
  private readonly toast = inject(ToastService);

  readonly auth = inject(AuthService);

  readonly resource = signal<Resource>('ventas');
  readonly rows = signal<Entry[]>([]);
  readonly selected = signal<Entry | null>(null);
  readonly history = signal<EventEntry[]>([]);
  readonly methods = signal<Method[]>([]);

  readonly listError = signal('');
  readonly detailError = signal('');
  readonly historyError = signal('');
  readonly methodsError = signal('');

  readonly methodsLoading = signal(false);
  readonly loading = signal(true);
  readonly detailLoading = signal(false);
  readonly historyLoading = signal(false);
  readonly hasHistory = signal(false);
  readonly processing = signal(false);

  readonly task = signal<Task | null>(null);
  readonly total = signal<number | null>(null);
  readonly offset = signal(0);
  readonly more = signal(false);

  readonly modules = modules;
  readonly pageSize = pageSize;
  readonly stateOf = stateOf;
  readonly nameOf = nameOf;
  readonly amount = amount;
  readonly dateLabel = dateLabel;
  readonly human = human;
  readonly groups = factGroups;
  readonly wideFact = wideFact;
  readonly totals = totals;
  readonly tone = stateTone;
  readonly paymentNotice = paymentNotice;
  readonly icons: Record<Resource, string> = {
    ventas: 'sales',
    pedidos: 'orders',
    pagos: 'payment',
    tickets: 'ticket',
    facturas: 'invoice',
  };
  readonly idMessages = {
    min: 'Usa un ID mayor que 0.',
    pattern: 'Usa un número entero, sin decimales.',
  };
  readonly range = computed(() => {
    const shown = this.rows().length;
    const total = this.total();
    return (
      `Mostrando ${shown ? this.offset() + 1 : 0}–${this.offset() + shown}` +
      (total === null ? '' : ` de ${total} registros`)
    );
  });
  /** Las notificaciones quedan detrás del diálogo: el resultado se repite en el detalle. */
  readonly notice = computed(() => {
    const last = outcome();
    return last && last.resource === this.resource() && last.id === this.selected()?.id
      ? last
      : null;
  });
  when(row: Entry) {
    return row.fecha || row.fecha_pedido || row.created_at || row.fecha_emision;
  }
  choice(fact: { label: string; value: string | number }) {
    if (fact.label === 'Tipo de persona') return choiceLabel(String(fact.value), String(fact.value));
    return fact.label === 'Tipo' ? human(String(fact.value)) : fact.value;
  }
  refunded(row: Entry) {
    this.announce(
      row,
      'success',
      'Devolución confirmada',
      'La compensación quedó registrada en caja.',
    );
  }
  private announce(
    row: Entry,
    tone: 'success' | 'info' | 'error',
    title: string,
    text: string,
    resource = this.resource(),
  ) {
    this.toast.show(tone, title, text);
    outcome.set({
      resource,
      id: row.id,
      tone: tone === 'success' ? 'positive' : tone === 'error' ? 'negative' : 'info',
      title,
      text,
    });
  }
  private readonly detailModal = viewChild<DgModal>('detail');
  private readonly filterForm = viewChild<NgForm>('filters');
  private readonly lookupForm = viewChild<NgForm>('lookup');
  readonly tasks = tasks;
  readonly next = orderNext;

  readonly paymentTabs = [
    { value: '', label: 'Todos' },
    { value: 'PENDIENTE', label: 'Pendientes' },
    { value: 'EN_PROCESO', label: 'En proceso' },
    { value: 'APROBADO', label: 'Aprobados' },
    { value: 'RECHAZADO', label: 'Rechazados' },
    { value: 'CANCELADO', label: 'Cancelados' },
  ];

  readonly mpEvents = signal<MercadoPagoEvent[]>([]);
  readonly mpOffset = signal(0);
  readonly mpOpen = signal(false);
  readonly mpLoading = signal(false);
  readonly mpError = signal('');

  async toggleMercadoPago() {
    this.mpOpen.update((open) => !open);
    if (this.mpOpen()) await this.loadMercadoPagoEvents(0);
  }

  async loadMercadoPagoEvents(offset: number) {
    if (!this.auth.isAdmin() || this.mpLoading() || offset < 0) return;
    this.mpLoading.set(true);
    this.mpOffset.set(offset);
    this.mpError.set('');
    this.mpEvents.set([]);
    const token = this.auth.token();
    try {
      const events = await this.service.mercadoPagoEvents(offset);
      if (this.auth.token() === token) this.mpEvents.set(events);
    } catch (error) {
      if (error instanceof HttpErrorResponse && error.status === 403) {
        this.mpError.set('Tu cuenta no tiene permiso para consultar estos eventos.');
      } else if (error instanceof HttpErrorResponse && error.status === 401) {
        this.mpError.set('Vuelve a iniciar sesión para consultar estos eventos.');
      } else if (error instanceof HttpErrorResponse && error.status === 0) {
        this.mpError.set('No se pudo conectar con el servidor para consultar los eventos.');
      } else {
        this.mpError.set('No se pudieron consultar los eventos de Mercado Pago.');
      }
    } finally {
      this.mpLoading.set(false);
    }
  }

  readonly paymentFilter = signal('');

  readonly datePeriod = signal('all');
  readonly detailOpen = signal(false);

  readonly datePeriods = [
    { value: 'all', label: 'Todo' },
    { value: 'today', label: 'Hoy' },
    { value: 'yesterday', label: 'Ayer' },
    { value: 'week', label: 'Últimos 7 días' },
    { value: 'month', label: 'Este mes' },
    { value: 'custom', label: 'Personalizado' },
  ];

  private dateKey(date: Date): string {
    const parts = new Intl.DateTimeFormat('en-CA', {
      timeZone: reportZone,
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
    }).formatToParts(date);

    const part = (type: string) =>
      parts.find(p => p.type === type)?.value ?? '';

    return `${part('year')}-${part('month')}-${part('day')}`;
  }

  setPeriod(period: string) {
    this.datePeriod.set(period);

    if (period === 'custom') {
      return;
    }

    const today = this.dateKey(new Date());

    const shift = (days: number) => {
      const date = new Date(today + 'T12:00:00Z');
      date.setUTCDate(date.getUTCDate() + days);
      return date.toISOString().slice(0, 10);
    };

    this.draft.desde = '';
    this.draft.hasta = '';

    switch (period) {
      case 'today':
        this.draft.desde = today;
        this.draft.hasta = today;
        break;

      case 'yesterday':
        this.draft.desde = shift(-1);
        this.draft.hasta = shift(-1);
        break;

      case 'week':
        this.draft.desde = shift(-6);
        this.draft.hasta = today;
        break;

      case 'month':
        this.draft.desde = today.slice(0, 7) + '-01';
        this.draft.hasta = today;
        break;
    }

    this.filter();
  }

  openDetail(row: Entry) {
    this.detailOpen.set(true);

    if (this.selectedId === row.id) {
      void this.reloadDetail();
      return;
    }

    void this.router.navigate([], {
      relativeTo: this.route,
      queryParams: { id: row.id },
      queryParamsHandling: 'merge',
    });
  }

  readonly approvedAmount = computed(() => {
    let cents = 0n;

    for (const row of this.rows()) {
      if (row.estado !== 'APROBADO' || !row.monto) {
        continue;
      }

      const match = /^(\d+)(?:\.(\d{1,2}))?$/.exec(row.monto);

      if (!match) {
        return '—';
      }

      cents +=
        BigInt(match[1]) * 100n +
        BigInt((match[2] ?? '').padEnd(2, '0'));
    }

    return amount(
      `${cents / 100n}.${String(cents % 100n).padStart(2, '0')}`,
    );
  });

  draft = initialFilters();

  private applied = initialFilters();
  private listVersion = 0;
  private detailVersion = 0;
  private selectedId: number | null = null;
  private routeReady = false;

  readonly orderNumber = signal('');
  readonly findingOrder = signal(false);
  readonly lookupError = signal('');

  constructor() {
    combineLatest([this.route.data, this.route.queryParamMap])
      .pipe(takeUntilDestroyed())
      .subscribe(([data, params]) => {
        const resource = data['resource'] as Resource;

        if (!(resource in modules)) {
          return;
        }

        const changed =
          !this.routeReady || this.resource() !== resource;

        this.routeReady = true;

        if (changed) {
          this.resource.set(resource);
          this.draft = initialFilters();
          this.paymentFilter.set('');
          this.datePeriod.set('all');

          if (resource === 'pedidos') {
            this.draft.cliente = params.get('cliente') ?? '';
          }

          this.applied = { ...this.draft };
          this.offset.set(0);
          this.task.set(null);

          if (resource === 'pagos') {
            void this.loadMethods();
          }

          void this.refresh();
        }

        const rawId = Number(params.get('id'));

        this.selectedId =
          Number.isSafeInteger(rawId) && rawId > 0
            ? rawId
            : null;

        void this.reloadDetail();
      });

    // El detalle depende de la dirección: se abre en cuanto aparece su diálogo.
    effect(() => this.detailModal()?.open());

    let revision = this.service.api.changed();

    effect(() => {
      const next = this.service.api.changed();

      if (next !== revision) {
        revision = next;

        untracked(() => {
          if (this.routeReady) {
            void this.refresh();
            void this.reloadDetail();
          }
        });
      }
    });
  }

  paymentCount(state: string) {
    return this.rows().filter(
      (row) => row.estado === state,
    ).length;
  }

  setPaymentFilter(state: string) {
    this.draft = {
      ...this.applied,
      estado: state,
    };

    this.filter();
  }

  async expireSales() {
    await this.dialogs.run(
      'Cancelar ventas vencidas',
      'Se revisarán hasta 100 ventas pendientes vencidas de la cadena y se liberarán sus reservas. Las ventas canceladas no se pueden reactivar.',
      async () => {
        const result = await this.service.api.post<{
          ventas_canceladas: number[];
        }>('/ventas/expirar', null);

        this.toast.show(
          'success',
          'Revisión completada',
          result.ventas_canceladas.length + ' ventas canceladas.',
        );
      },
      'Revisar y cancelar',
      true,
    );
  }

  readonly findOrder = async () => {
    const number = this.orderNumber().trim();

    if (!number || this.findingOrder()) {
      return;
    }

    this.findingOrder.set(true);
    this.lookupError.set('');

    try {
      const order = await this.service.api.get<Entry>(
        '/pedidos/numero/' + encodeURIComponent(number),
      );

      if (
        !this.destroy.destroyed &&
        this.resource() === 'pedidos'
      ) {
        await this.router.navigate(this.url('pedidos'), {
          queryParams: { id: order.id },
        });
      }
    } catch (error) {
      const text =
        error instanceof HttpErrorResponse && error.status === 404
          ? 'No existe un pedido con este número. Revísalo e inténtalo de nuevo.'
          : errorMessage(error);
      this.lookupError.set(text);
      const control = this.lookupForm()?.form.get('numeroPedido');
      control?.setErrors({ server: text });
      control?.markAsTouched();
    } finally {
      this.findingOrder.set(false);
    }
  };

  url(r: Resource) {
    return [
      '/',
      this.auth.isAdmin() ? 'admin' : 'empleado',
      routeNames[r],
    ];
  }

  async loadMethods() {
    this.methodsLoading.set(true);
    this.methodsError.set('');

    try {
      this.methods.set(
        await this.service.api.get<Method[]>('/pagos/metodos'),
      );
    } catch (error) {
      this.methodsError.set(errorMessage(error));
    } finally {
      this.methodsLoading.set(false);
    }
  }

  async refresh() {
    const version = ++this.listVersion;

    this.loading.set(true);
    this.listError.set('');

    try {
      const result = await this.service.list(
        this.resource(),
        this.applied,
        this.offset(),
      );

      if (
        version !== this.listVersion ||
        this.destroy.destroyed
      ) {
        return;
      }

      this.rows.set(result.rows);
      this.total.set(result.total);
      this.more.set(result.more);
    } catch (e) {
      if (version === this.listVersion) {
        this.rows.set([]);
        this.more.set(false);
        this.total.set(null);
        this.listError.set(errorMessage(e));
      }
    } finally {
      if (version === this.listVersion) {
        this.loading.set(false);
      }
    }
  }

  async reloadDetail() {
    this.detailOpen.set(this.selectedId !== null);
    const id = this.selectedId;
    const version = ++this.detailVersion;

    this.detailError.set('');
    this.historyError.set('');
    this.hasHistory.set(false);
    this.history.set([]);
    this.selected.set(null);
    this.detailLoading.set(!!id);
    this.historyLoading.set(false);

    if (!id) {
      return;
    }

    try {
      const result = await this.service.detail(
        this.resource(),
        id,
      );

      if (
        version !== this.detailVersion ||
        this.destroy.destroyed
      ) {
        return;
      }

      this.selected.set(result);

      if (this.resource() !== 'tickets') {
        void this.loadHistory();
      }
    } catch (e) {
      if (this.detailVersion === version) {
        this.detailError.set(errorMessage(e));
      }
    } finally {
      if (version === this.detailVersion) {
        this.detailLoading.set(false);
      }
    }
  }

  async loadHistory() {
    const version = this.detailVersion;
    const id = this.selectedId;

    if (!id || this.historyLoading()) {
      return;
    }

    this.historyLoading.set(true);
    this.historyError.set('');

    try {
      const next = await this.service.history(
        this.resource(),
        id,
        this.history().length,
      );

      if (version !== this.detailVersion) {
        return;
      }

      this.history.update((old) => [...old, ...next]);
      this.hasHistory.set(next.length === pageSize);
    } catch (e) {
      if (version === this.detailVersion) {
        this.historyError.set(errorMessage(e));
      }
    } finally {
      if (version === this.detailVersion) {
        this.historyLoading.set(false);
      }
    }
  }

  /** Un aviso anterior no impide volver a consultar. */
  retry() {
    for (const form of [this.filterForm(), this.lookupForm()])
      if (form) clearServerIssues(form.form);
  }

  readonly submitFilters = () => this.filter();

  filter() {
    if (
      this.draft.desde &&
      this.draft.hasta &&
      this.draft.desde > this.draft.hasta
    ) {
      const control = this.filterForm()?.form.get('hasta');
      control?.setErrors({
        server: 'La fecha final debe ser igual o posterior a la inicial.',
      });
      control?.markAsTouched();

      return;
    }

    this.applied = { ...this.draft };
    this.paymentFilter.set(this.draft.estado);
    this.offset.set(0);

    void this.refresh();
  }

  clear() {
    this.datePeriod.set('all');
    this.draft = initialFilters();
    this.filter();
  }

  page(step: number) {
    this.offset.update((offset) =>
      Math.max(0, offset + step * pageSize),
    );

    void this.refresh();
  }

  closeDetail() {
    return this.detailModal()?.close();
  }

  /** El diálogo terminó de cerrarse. */
  close() {
    this.detailOpen.set(false);
    outcome.set(null);
    this.task.set(null);
    void this.router.navigate([], {
      relativeTo: this.route,
      queryParams: {},
    });
  }

  canPay(row: Entry) {
    return (
      row.estado === 'PENDIENTE' &&
      (
        this.resource() === 'pedidos' ||
        (
          !!row.vence_at &&
          new Date(row.vence_at).getTime() > Date.now()
        )
      )
    );
  }

  canInvoice(row: Entry) {
    return (
      row.estado === 'CONFIRMADA' &&
      (this.auth.isAdmin() || !!row.cliente_id)
    );
  }

  paymentState(state: string) {
    const title =
      state === 'APROBADO'
        ? 'Confirmar pago'
        : state === 'RECHAZADO'
          ? 'Rechazar pago'
          : 'Cancelar pago';

    this.task.set(
      transition(
        'pago-estado',
        state,
        title,
        state === 'APROBADO'
          ? 'La aprobación registrará el cobro completo y confirmará la venta asociada.'
          : 'Se actualizará el registro del pago y su historial.',
        state !== 'APROBADO',
      ),
    );
  }

  orderState(state: string) {
    this.task.set(
      transition(
        'pedido-estado',
        state,
        state === 'CANCELADO'
          ? 'Cancelar pedido'
          : 'Actualizar pedido',
        state === 'CANCELADO'
          ? 'Se cancelará el pedido y se liberarán las existencias reservadas.'
          : 'El nuevo estado quedará registrado en el historial del pedido.',
        state === 'CANCELADO',
      ),
    );
  }

  async retryInvoiceNotice(row: Entry) {
    if (!this.auth.isAdmin() || this.processing() || row.estado !== 'EMITIDA' || row.aviso_enviado !== false) return;
    this.processing.set(true);
    try {
      await this.service.api.post<Entry>('/facturas/' + row.id + '/notificar', {});
      this.announce(row, 'success', 'Aviso aceptado por Resend', 'Factura de la venta #' + row.venta_id);
    } catch (error) {
      this.announce(row, 'error', 'Aviso pendiente', errorMessage(error));
    } finally {
      this.processing.set(false);
    }
  }

  invoiceState(state: string) {
    this.task.set(
      transition(
        'factura-estado',
        state,
        state === 'EMITIDA'
          ? 'Registrar emisión externa'
          : 'Cancelar solicitud',
        state === 'EMITIDA'
          ? 'Registra únicamente un documento ya emitido por el proveedor externo. Se enviará un aviso al correo fiscal.'
          : 'Se cerrará la solicitud fiscal y se conservará su historial.',
        state === 'CANCELADA',
      ),
    );
  }

  async saved(result: {
    resource: Resource;
    entry: Entry;
  }) {
    this.task.set(null);

    // Solo el estado que devuelve el servidor permite anunciar un pago confirmado.
    const payment = result.resource === 'pagos';
    const approved = payment && result.entry.estado === 'APROBADO';
    const title = approved
      ? 'Pago confirmado'
      : payment && result.entry.estado === 'PENDIENTE'
        ? 'Pago pendiente de verificación'
        : payment
          ? 'Pago actualizado'
          : 'Operación registrada';

    this.announce(
      result.entry,
      payment && !approved ? 'info' : 'success',
      title,
      nameOf(result.entry, result.resource) + ' · ' + human(stateOf(result.entry)),
      result.resource,
    );

    await this.router.navigate(this.url(result.resource), {
      queryParams: { id: result.entry.id },
    });
  }

  async ticket(row: Entry) {
    if (this.processing()) {
      return;
    }

    this.processing.set(true);

    try {
      const entry = await this.service.api.post<Entry>(
        '/tickets/venta/' + row.id,
        {},
      );

      if (this.auth.isAdmin()) {
        await this.saved({
          entry,
          resource: 'tickets',
        });
      } else {
        await printTicketHtml(
          await this.service.api.html(
            '/tickets/' + entry.id + '/imprimir',
          ),
        );
      }
    } catch (e) {
      this.announce(
        row,
        'error',
        'Ticket no disponible',
        errorMessage(e),
      );
    } finally {
      this.processing.set(false);
    }
  }

  async print(row: Entry) {
    if (this.processing()) {
      return;
    }

    this.processing.set(true);

    try {
      await printTicketHtml(
        await this.service.api.html(
          '/tickets/' + row.id + '/imprimir',
        ),
      );
    } catch (e) {
      this.announce(
        row,
        'error',
        'No se pudo imprimir',
        errorMessage(e),
      );
    } finally {
      this.processing.set(false);
    }
  }

  subtitle(row: Entry) {
    switch (this.resource()) {
      case 'ventas':
        return (
          'Sucursal ' +
          row.sucursal_id +
          (
            row.empleado_id
              ? ' · Empleado ' + row.empleado_id
              : ''
          )
        );

      case 'pedidos':
        return (
          'Sucursal ' +
          row.sucursal_id +
          ' · Cliente ' +
          row.cliente_id
        );

      case 'pagos':
        return (
          (
            row.venta_id
              ? 'Venta #' + row.venta_id
              : row.pedido_id
                ? 'Pedido #' + row.pedido_id
                : 'Pago'
          ) +
          ' · ' +
          (
            this.methods().find(
              (m) => m.id === row.metodo_pago_id,
            )?.nombre ??
            'Método #' + row.metodo_pago_id
          )
        );

      case 'tickets':
        return (
          row.sucursal_nombre +
          ' · Venta #' +
          row.venta?.id
        );

      case 'facturas':
        return (
          row.razon_social +
          ' · Venta #' +
          row.venta_id
        );
    }
  }
}