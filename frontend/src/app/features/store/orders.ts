import {
  ChangeDetectionStrategy,
  Component,
  Injector,
  ViewEncapsulation,
  afterNextRender,
  computed,
  inject,
  signal,
  viewChild,
} from '@angular/core';
import { FormsModule, NgForm } from '@angular/forms';
import { ActivatedRoute } from '@angular/router';
import { StorePage, Order, Tracking } from './common';
import { printTicketHtml } from '../commerce/print-ticket';
import { errorMessage } from '../../core/http/api';
import { fieldNames, knownIssues, stateTone } from '../commerce/commerce-view';
import { dateLabel, human } from '../commerce/models';
import { EmptyState, Skeleton } from '../../shared/components/feedback/feedback';
import { NavIcon } from '../../shared/components/icon/icon';
import { DgAlert } from '../../shared/ui/alert';
import { DgBadge } from '../../shared/ui/badge';
import { DgButton } from '../../shared/ui/button';
import { DgControl, DgField } from '../../shared/ui/forms/field';
import { DgForm } from '../../shared/ui/forms/form';
import { applyServerIssues, clearServerIssues } from '../../shared/ui/forms/server-issues';
import { DgPagination } from '../../shared/ui/pagination';

type Kind = 'assign' | 'state' | 'settle';

@Component({
  imports: [
    FormsModule,
    EmptyState,
    Skeleton,
    NavIcon,
    DgAlert,
    DgBadge,
    DgButton,
    DgControl,
    DgField,
    DgForm,
    DgPagination,
  ],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './orders.html',
  // Comparte la presentación de Comercio. Se carga con esta ruta diferida.
  styleUrls: [
    '../../../styles/design-system.css',
    '../admin/catalog/catalog.css',
    '../commerce/commerce.css',
  ],
  encapsulation: ViewEncapsulation.None,
})
export class Orders extends StorePage {
  private route = inject(ActivatedRoute);
  private readonly injector = inject(Injector);
  private readonly stateForm = viewChild<NgForm>('stateForm');
  private readonly assignForm = viewChild<NgForm>('assignForm');
  private readonly settleForm = viewChild<NgForm>('settleForm');
  readonly human = human;
  readonly dateLabel = dateLabel;
  readonly tone = stateTone;
  readonly loading = signal<'list' | 'detail' | null>('list');
  readonly listError = signal('');
  readonly saveState = () => this.act('state');
  readonly saveCourier = () => this.act('assign');
  readonly saveCash = () => this.act('settle');
  readonly idMessages = {
    min: 'Usa un ID mayor que 0.',
    pattern: 'Usa un número entero, sin decimales.',
  };
  readonly rows = computed(() =>
    this.courier
      ? this.assigned().map((r) => ({
          id: r.pedido_id,
          folio: r.folio,
          estado: r.estado,
          total: r.total,
          tracking: r as Tracking | null,
        }))
      : this.orders().map((r) => ({
          id: r.id,
          folio: r.numero_pedido,
          estado: r.estado,
          total: r.total,
          tracking: null,
        })),
  );
  readonly courier = this.route.snapshot.data['courier'] === true;
  readonly title = this.courier ? 'Entregas asignadas' : 'Pedidos disponibles';
  readonly orders = signal<Order[]>([]);
  readonly assigned = signal<Tracking[]>([]);
  readonly selected = signal<Tracking | null>(null);
  offset = 0;
  more = false;
  state = '';
  reason = '';
  received = '';
  employee: number | null = null;
  shift: number | null = null;
  reference = '';

  ngOnInit() {
    void this.run(async () => {
      if (!(await this.list())) return;
      const id = Number(this.route.snapshot.queryParamMap.get('pedido'));
      if (id && !this.courier) await this.open(id);
    });
  }

  address(d: Record<string, string>) {
    const join = (keys: string[], glue: string) =>
      keys
        .map((key) => d[key])
        .filter(Boolean)
        .join(glue);
    return [
      join(['calle', 'exterior', 'interior'], ' '),
      d['colonia'],
      join(['municipio', 'codigo_postal'], ' '),
    ]
      .filter(Boolean)
      .join(', ');
  }

  refresh() {
    this.notice.set('');
    return this.run(async () => void (await this.list()));
  }

  page(step: number) {
    this.offset += step * 20;
    return this.refresh();
  }

  async list(): Promise<boolean> {
    this.selected.set(null);
    this.listError.set('');
    this.loading.set('list');
    try {
      await this.load();
      return true;
    } catch (e) {
      this.listError.set(errorMessage(e));
      return false;
    } finally {
      this.loading.set(null);
    }
  }

  private async load() {
    if (this.courier) {
      const r = await this.api.get<Tracking[]>('/reparto/asignadas', {
        limit: 20,
        offset: this.offset,
      });
      this.assigned.set(r);
      this.more = r.length === 20;
    } else {
      const r = await this.api.get<{ pedidos: Order[]; total: number }>('/pedidos', {
        limit: 20,
        offset: this.offset,
      });
      this.orders.set(r.pedidos);
      this.more = this.offset + 20 < r.total;
    }
  }

  async open(id: number) {
    this.loading.set('detail');
    try {
      this.choose(await this.api.get<Tracking>('/movil/pedidos/' + id));
    } catch (e) {
      if ((e as { status?: number }).status === 404)
        throw Error('Este pedido carece de seguimiento móvil. Consulta el historial comercial.');
      throw e;
    } finally {
      this.loading.set(null);
    }
  }

  detail(id: number) {
    this.notice.set('');
    return this.run(() => this.open(id));
  }

  choose(r: Tracking) {
    this.error.set('');
    this.selected.set(r);
    this.state = '';
    this.reference = '';
    this.received = '';
    this.reason = '';
    this.employee = null;
    this.shift = null;
  }

  states(r: Tracking) {
    if (this.courier)
      return ['LISTO_PARA_ENVIO', 'ENTREGA_FALLIDA'].includes(r.estado)
        ? ['EN_CAMINO']
        : r.estado === 'EN_CAMINO'
          ? ['ENTREGADO', 'ENTREGA_FALLIDA']
          : [];
    const transitions: Record<string, string> = {
      CONFIRMADO: 'PREPARANDO',
      PREPARANDO: r.modalidad === 'DOMICILIO' ? 'LISTO_PARA_ENVIO' : 'LISTO_PARA_RECOGER',
      LISTO_PARA_RECOGER: 'ENTREGADO',
    };
    if (r.metodo === 'CONTRA_ENTREGA' || r.estado_pago === 'APROBADO')
      transitions['RECIBIDO'] = 'CONFIRMADO';
    return [
      transitions[r.estado],
      ...(['CANCELADO', 'ENTREGADO'].includes(r.estado) ? [] : ['CANCELADO']),
    ].filter(Boolean);
  }

  print(id: number) {
    return this.run(async () =>
      printTicketHtml(await this.api.html('/tickets/' + id + '/imprimir')),
    );
  }

  /** Un aviso anterior no impide volver a intentarlo. */
  retry() {
    for (const form of [this.stateForm(), this.assignForm(), this.settleForm()])
      if (form) clearServerIssues(form.form);
    this.error.set('');
  }

  private async act(kind: Kind) {
    const r = this.selected();
    if (!r || this.busy()) return;
    const path = '/operacion/pedidos/' + r.pedido_id;
    let failure: unknown;
    this.busy.set(true);
    this.error.set('');
    try {
      const ok = await this.dialogs.run(
        { assign: 'Asignar repartidor', state: 'Actualizar estado', settle: 'Conciliar efectivo' }[
          kind
        ],
        r.folio +
          ' · ' +
          (kind === 'state'
            ? human(r.estado) + ' → ' + human(this.state)
            : kind === 'assign'
              ? 'Empleado #' + this.employee
              : 'Turno #' + this.shift + ' · ' + this.peso(r.total)),
        async () => {
          try {
            await this.send(kind, r, path);
          } catch (error) {
            // La confirmación se cierra y el error aparece junto al campo responsable.
            failure = error;
          }
        },
        'Confirmar',
        ['CANCELADO', 'ENTREGA_FALLIDA'].includes(kind === 'state' ? this.state : ''),
      );
      if (failure) return this.fail(kind, failure);
      if (ok) {
        this.notice.set('Operación confirmada para ' + r.folio);
        if ((await this.list()) && !this.courier) await this.open(r.pedido_id);
      }
    } catch (error) {
      this.error.set(errorMessage(error));
    } finally {
      this.busy.set(false);
    }
  }

  private async send(kind: Kind, r: Tracking, path: string) {
    if (kind === 'assign') await this.api.put(path + '/repartidor', { empleado_id: this.employee });
    if (kind === 'settle')
      await this.api.post(path + '/conciliar/' + this.shift, {
        referencia: this.reference.trim(),
      });
    if (kind === 'state')
      await this.api.post((this.courier ? '/reparto/asignadas/' + r.pedido_id : path) + '/estado', {
        estado: this.state,
        ...(['CANCELADO', 'ENTREGA_FALLIDA'].includes(this.state)
          ? { motivo: this.reason.trim() }
          : {}),
        ...(this.courier && r.metodo === 'CONTRA_ENTREGA' && this.state === 'ENTREGADO'
          ? { efectivo_recibido: this.received }
          : {}),
      });
  }

  private fail(kind: Kind, error: unknown) {
    const form = { assign: this.assignForm, state: this.stateForm, settle: this.settleForm }[
      kind
    ]();
    const notice = form
      ? applyServerIssues(form.form, error, fieldNames, knownIssues)
      : errorMessage(error);
    this.error.set(notice);
    if (notice)
      afterNextRender(
        () => document.querySelector('.trade-issue')?.scrollIntoView({ block: 'nearest' }),
        { injector: this.injector },
      );
  }
}
