import { Component, ViewEncapsulation, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { StorePage, Named } from './common';
import { EmptyState, Skeleton } from '../../shared/components/feedback/feedback';
import { DgAlert } from '../../shared/ui/alert';
import { DgButton } from '../../shared/ui/button';
import { DgControl, DgField } from '../../shared/ui/forms/field';
import { DgForm } from '../../shared/ui/forms/form';
interface Policy {
  habilitada: boolean;
  contra_entrega: boolean;
  zona_horaria: string;
  minimo: string | null;
  gratis_desde: string | null;
  max_km: string | null;
  horarios: { dia: number; inicio: string; fin: string }[];
  tarifas: { desde: string; hasta: string; tarifa: string }[];
}
abstract class BranchPage extends StorePage {
  readonly branches = signal<Named[]>([]);
  branch: number | null = null;
  async loadBranches() {
    this.branches.set((await this.api.get<{ sucursales: Named[] }>('/sucursales')).sucursales);
  }
}
@Component({
  imports: [FormsModule, EmptyState, Skeleton, DgAlert, DgButton, DgControl, DgField, DgForm],
  templateUrl: './policy.html',
  // Comparte la presentación de Comercio. Se carga con esta ruta diferida.
  styleUrls: [
    '../../../styles/design-system.css',
    '../admin/catalog/catalog.css',
    '../commerce/commerce.css',
    './policy.css',
  ],
  encapsulation: ViewEncapsulation.None,
})
export class PolicyPage extends BranchPage {
  readonly current = signal<Policy | null>(null);
  readonly submit = () => this.save();
  readonly money = { pattern: 'Usa solo números y hasta dos decimales, por ejemplo 25.50.' };
  readonly days = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
  ngOnInit() {
    void this.run(() => this.loadBranches());
  }
  load() {
    this.current.set(null);
    this.notice.set('');
    if (this.branch)
      return this.run(async () =>
        this.current.set(
          await this.api.get<Policy>('/administracion/sucursales/' + this.branch + '/reparto'),
        ),
      );
    return;
  }
  save() {
    const p = this.current();
    if (!p) return;
    return this.run(async () => {
      await this.dialogs.run(
        'Guardar cobertura y tarifas',
        'Las nuevas cotizaciones utilizarán esta configuración.',
        async () => {
          this.current.set(
            await this.api.put<Policy>('/administracion/sucursales/' + this.branch + '/reparto', {
              ...p,
              max_km: p.max_km || null,
              minimo: p.minimo || null,
              gratis_desde: p.gratis_desde || null,
            }),
          );
          this.notice.set('Configuración guardada.');
        },
      );
    });
  }
}
@Component({
  imports: [FormsModule, Skeleton, DgAlert, DgButton, DgControl, DgField, DgForm],
  template: `<section class="page catalog-page trade-page">
    <section class="panel" aria-label="Asignación de catálogo">
      <div class="trade-head trade-panel-head">
        <h2 class="trade-title">Asignación de catálogo</h2>
      </div>
      <form class="trade-lookup policy-search" (ngSubmit)="search()">
        <dg-field label="Buscar producto"
          ><input dgControl name="q" [(ngModel)]="q" maxlength="100" autocomplete="off"
        /></dg-field>
        <button type="submit" dgButton="secondary" [disabled]="busy()">Buscar</button>
      </form>
      @if (error()) {
        <dg-alert tone="negative">{{ error() }}</dg-alert>
      }
      @if (notice()) {
        <dg-alert tone="positive">{{ notice() }}</dg-alert>
      }
      @if (loading()) {
        <dg-skeleton shape="table" [rows]="2" label="Consultando productos" />
      } @else {
        @if (!error() && !products().length) {
          <p class="trade-quiet" role="status">Sin productos para esta búsqueda.</p>
        }
        <form class="trade-task-form trade-query" [dgForm]="submit" novalidate>
          <div class="dg-grid" style="--columns: 3">
            <dg-field label="Producto" [messages]="{ required: 'Selecciona un producto.' }"
              ><select dgControl required name="product" [(ngModel)]="product">
                <option [ngValue]="null">Selecciona</option>
                @for (p of products(); track p.id) {
                  <option [ngValue]="p.id">{{ p.nombre }}</option>
                }
              </select></dg-field
            >
            <dg-field label="Sucursal" [messages]="{ required: 'Selecciona una sucursal.' }"
              ><select dgControl required name="branch" [(ngModel)]="branch">
                <option [ngValue]="null">Selecciona</option>
                @for (b of branches(); track b.id) {
                  <option [ngValue]="b.id">{{ b.nombre }}</option>
                }
              </select></dg-field
            >
            <dg-field label="Acción"
              ><select dgControl name="operation" [(ngModel)]="assign">
                <option [ngValue]="true">Asignar</option>
                <option [ngValue]="false">Desasignar</option>
              </select></dg-field
            >
          </div>
          <button type="submit" dgButton [disabled]="busy()">Aplicar</button>
        </form>
      }
    </section>
  </section>`,
  // Comparte la presentación de Comercio. Se carga con esta ruta diferida.
  styleUrls: [
    '../../../styles/design-system.css',
    '../admin/catalog/catalog.css',
    '../commerce/commerce.css',
    './policy.css',
  ],
  encapsulation: ViewEncapsulation.None,
})
export class AssignmentPage extends BranchPage {
  readonly products = signal<Named[]>([]);
  readonly loading = signal(true);
  readonly submit = () => this.save();
  q = '';
  product: number | null = null;
  assign = true;
  ngOnInit() {
    void this.consult(async () => {
      await this.loadBranches();
      await this.load();
    });
  }
  async load() {
    this.products.set(
      (
        await this.api.get<{ productos: Named[] }>('/productos', {
          busqueda: this.q.trim(),
          limit: 50,
        })
      ).productos,
    );
    this.product = null;
  }
  search() {
    return this.consult(() => this.load());
  }
  private async consult(action: () => Promise<void>) {
    if (this.busy()) return;
    this.loading.set(true);
    await this.run(action);
    this.loading.set(false);
  }
  save() {
    if (!this.product || !this.branch) return;
    const path = '/pos/sucursales/' + this.branch + '/productos/' + this.product;
    return this.run(async () => {
      await this.dialogs.run(
        this.assign ? 'Asignar producto' : 'Desasignar producto',
        'Sucursal #' + this.branch + ' · Producto #' + this.product,
        async () => {
          if (this.assign) await this.api.put(path, {});
          else await this.api.remove(path);
          this.notice.set('Asignación actualizada.');
        },
      );
    });
  }
}
