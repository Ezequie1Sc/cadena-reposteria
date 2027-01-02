import { Component, ViewEncapsulation, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { StorePage } from './common';
import { dateLabel, human, type EventEntry } from '../commerce/models';
import { EmptyState, Skeleton } from '../../shared/components/feedback/feedback';
import { DgAlert } from '../../shared/ui/alert';
import { DgButton } from '../../shared/ui/button';
import { DgControl, DgField } from '../../shared/ui/forms/field';
import { DgForm } from '../../shared/ui/forms/form';
import { DgPagination } from '../../shared/ui/pagination';
@Component({
  imports: [
    FormsModule,
    EmptyState,
    Skeleton,
    DgAlert,
    DgButton,
    DgControl,
    DgField,
    DgForm,
    DgPagination,
  ],
  template: `<section class="page catalog-page trade-page">
    <section class="panel" aria-label="Auditoría comercial">
      <div class="trade-head trade-panel-head">
        <h2 class="trade-title">Auditoría comercial</h2>
      </div>
      <form class="trade-task-form trade-query" [dgForm]="submit" novalidate>
        <div class="dg-grid">
          <dg-field label="Recurso"
            ><select dgControl [(ngModel)]="resource" name="resource">
              @for (r of resources; track r) {
                <option [value]="r">{{ r[0].toUpperCase() + r.slice(1) }}</option>
              }
            </select></dg-field
          >
          <dg-field
            label="ID del registro"
            [messages]="{
              required: 'Ingresa el ID del registro.',
              min: 'Usa un ID mayor que 0.',
              pattern: 'Usa un número entero, sin decimales.',
            }"
            ><input
              dgControl
              type="number"
              inputmode="numeric"
              required
              min="1"
              pattern="[0-9]+"
              name="identifier"
              [(ngModel)]="id"
          /></dg-field>
        </div>
        <button type="submit" dgButton [disabled]="busy()">Consultar historial</button>
      </form>
    </section>
    @if (error()) {
      <dg-alert tone="negative">{{ error() }}</dg-alert>
    }
    @if (applied) {
      <section class="panel catalog-view" aria-label="Historial del registro">
        <div class="trade-head trade-panel-head">
          <h2 class="trade-title">
            {{ applied.resource[0].toUpperCase() + applied.resource.slice(1) }} #{{ applied.id }}
          </h2>
        </div>
        @if (busy()) {
          <dg-skeleton shape="table" [rows]="4" label="Consultando eventos" />
        } @else if (rows().length) {
          <ol class="trade-timeline">
            @for (e of rows(); track e.id) {
              <li>
                <strong>{{ human(e.estado) }}</strong>
                <span
                  >{{ dateLabel(e.created_at) }} ·
                  {{ e.usuario_id === null ? 'Sistema' : 'Usuario #' + e.usuario_id }}</span
                >
                @if (e.motivo) {
                  <p>{{ e.motivo }}</p>
                }
              </li>
            }
          </ol>
        } @else if (!error()) {
          <dg-empty
            icon="orders"
            title="Sin eventos en esta página"
            description="Los cambios de este registro aparecerán aquí."
          />
        }
        @if (offset || rows().length === 20) {
          <dg-pagination
            [hasPrev]="offset > 0"
            [hasNext]="rows().length === 20"
            [disabled]="busy()"
            (prev)="load(offset - 20)"
            (next)="load(offset + 20)"
          />
        }
      </section>
    }
  </section>`,
  // Comparte la presentación de Comercio. Se carga con esta ruta diferida.
  styleUrls: [
    '../../../styles/design-system.css',
    '../admin/catalog/catalog.css',
    '../commerce/commerce.css',
  ],
  encapsulation: ViewEncapsulation.None,
})
export class Audit extends StorePage {
  readonly resources = ['ventas', 'pagos', 'pedidos', 'facturas'];
  resource = 'ventas';
  id: number | null = null;
  offset = 0;
  applied: { resource: string; id: number } | null = null;
  readonly rows = signal<EventEntry[]>([]);
  readonly human = human;
  readonly dateLabel = dateLabel;
  readonly submit = () => this.apply();
  apply() {
    if (!this.id) return;
    this.applied = { resource: this.resource, id: this.id };
    return this.load(0);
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
