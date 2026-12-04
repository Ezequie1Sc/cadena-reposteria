import { Component, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { StorePage } from './common';
import type { EventEntry } from '../commerce/models';
import { reportZone } from '../../core/config/api-config';
@Component({
  imports: [FormsModule],
  template: `<section class="work">
    <h1>Auditoría comercial</h1>
    <article class="panel">
      <form class="flow" (ngSubmit)="apply()" ngNativeValidate>
        <label
          >Recurso<select [(ngModel)]="resource" name="resource">
            @for (r of resources; track r) {
              <option>{{ r }}</option>
            }
          </select></label
        ><label
          >ID del registro<input
            type="number"
            required
            min="1"
            name="identifier"
            [(ngModel)]="id" /></label
        ><button class="btn btn-primary" [disabled]="busy()">Consultar historial</button>
      </form>
      @if (busy()) {
        <p role="status">Consultando eventos…</p>
      }
      @if (error()) {
        <p role="alert">{{ error() }}</p>
      }
      @if (applied) {
        <h2>{{ applied.resource }} #{{ applied.id }}</h2>
        @for (e of rows(); track e.id) {
          <div class="line">
            <div>
              <strong>{{ e.estado }}</strong>
              <p>{{ e.motivo }}</p>
            </div>
            <small
              >{{ e.usuario_id === null ? 'Sistema' : 'Usuario #' + e.usuario_id }} ·
              {{ date(e.created_at) }}</small
            >
          </div>
        } @empty {
          <p>Sin eventos en esta página.</p>
        }
        <div class="actions">
          <button class="btn" [disabled]="busy() || !offset" (click)="load(offset - 20)">
            Anterior</button
          ><button
            class="btn"
            [disabled]="busy() || rows().length < 20"
            (click)="load(offset + 20)"
          >
            Siguiente
          </button>
        </div>
      }
    </article>
  </section>`,
})
export class Audit extends StorePage {
  readonly resources = ['ventas', 'pagos', 'pedidos', 'facturas'];
  resource = 'ventas';
  id: number | null = null;
  offset = 0;
  applied: { resource: string; id: number } | null = null;
  readonly rows = signal<EventEntry[]>([]);
  date(v: string) {
    return new Date(v).toLocaleString('es-MX', { timeZone: reportZone });
  }
  apply() {
    if (!this.id) return;
    this.applied = { resource: this.resource, id: this.id };
    this.load(0);
  }
  load(offset: number) {
    const r = this.applied;
    if (!r) return;
    this.offset = offset;
    this.rows.set([]);
    return this.run(async () =>
      this.rows.set(
        await this.api.get<EventEntry[]>('/' + r.resource + '/' + r.id + '/historial', {
          limit: 20,
          offset,
        }),
      ),
    );
  }
}
