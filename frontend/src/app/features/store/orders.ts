import { ChangeDetectionStrategy, Component, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { ActivatedRoute } from '@angular/router';
import { StorePage, Order, Tracking } from './common';
import { printTicketHtml } from '../commerce/print-ticket';
import { DgBadge, type BadgeTone } from '../../shared/ui/badge';

@Component({
  imports: [FormsModule, DgBadge],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './orders.html',
  styleUrl: './orders.css',
})
export class Orders extends StorePage {
  private route = inject(ActivatedRoute);
  readonly courier = this.route.snapshot.data['courier'] === true;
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
      await this.list();
      const id = Number(this.route.snapshot.queryParamMap.get('pedido'));
      if (id && !this.courier) await this.open(id);
    });
  }

  statusTone(status: string): BadgeTone {
    if (['ENTREGADO', 'COMPLETADO', 'LISTO_PARA_RECOGER', 'LISTO_PARA_ENVIO', 'APROBADO'].includes(status)) {
      return 'positive';
    }
    if (['CANCELADO', 'ENTREGA_FALLIDA', 'RECHAZADO'].includes(status)) {
      return 'negative';
    }
    if (['EN_CAMINO', 'PREPARANDO', 'CONFIRMADO'].includes(status)) {
      return 'warning';
    }
    return 'neutral';
  }

  refresh() {
    return this.run(() => this.list());
  }

  async list() {
    this.selected.set(null);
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
    try {
      this.choose(await this.api.get<Tracking>('/movil/pedidos/' + id));
    } catch (e) {
      if ((e as { status?: number }).status === 404)
        throw Error('Este pedido carece de seguimiento móvil. Consulta el historial comercial.');
      throw e;
    }
  }

  detail(id: number) {
    return this.run(() => this.open(id));
  }

  choose(r: Tracking) {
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

  act(kind: 'assign' | 'state' | 'settle') {
    const r = this.selected();
    if (!r) return;
    const path = '/operacion/pedidos/' + r.pedido_id;
    return this.run(async () => {
      const ok = await this.dialogs.run(
        { assign: 'Asignar repartidor', state: 'Actualizar estado', settle: 'Conciliar efectivo' }[
          kind
        ],
        r.folio +
          ' · ' +
          (kind === 'state'
            ? this.state
            : kind === 'assign'
              ? 'Empleado #' + this.employee
              : 'Turno #' + this.shift),
        async () => {
          if (kind === 'assign')
            await this.api.put(path + '/repartidor', { empleado_id: this.employee });
          if (kind === 'settle')
            await this.api.post(path + '/conciliar/' + this.shift, {
              referencia: this.reference.trim(),
            });
          if (kind === 'state')
            await this.api.post(
              (this.courier ? '/reparto/asignadas/' + r.pedido_id : path) + '/estado',
              {
                estado: this.state,
                ...(['CANCELADO', 'ENTREGA_FALLIDA'].includes(this.state)
                  ? { motivo: this.reason.trim() }
                  : {}),
                ...(this.courier && r.metodo === 'CONTRA_ENTREGA' && this.state === 'ENTREGADO'
                  ? { efectivo_recibido: this.received }
                  : {}),
              },
            );
        },
      );
      if (ok) {
        this.notice.set('Operación confirmada para ' + r.folio);
        await this.list();
        if (!this.courier) await this.open(r.pedido_id);
      }
    });
  }
}
