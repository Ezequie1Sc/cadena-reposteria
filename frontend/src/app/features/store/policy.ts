import { Component, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { StorePage, Named } from './common';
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
@Component({ imports: [FormsModule], templateUrl: './policy.html' })
export class PolicyPage extends BranchPage {
  readonly current = signal<Policy | null>(null);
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
  imports: [FormsModule],
  template: `<section class="work">
    <h1>Asignación de catálogo</h1>
    <article class="panel">
      <form class="flow" (ngSubmit)="search()">
        <label>Buscar producto<input name="q" [(ngModel)]="q" maxlength="100" /></label
        ><button class="btn" [disabled]="busy()">Buscar</button>
      </form>
      <form class="flow" (ngSubmit)="save()" ngNativeValidate>
        <label
          >Producto<select required name="product" [(ngModel)]="product">
            <option [ngValue]="null">Selecciona</option>
            @for (p of products(); track p.id) {
              <option [ngValue]="p.id">{{ p.nombre }}</option>
            }
          </select></label
        >
        <label
          >Sucursal<select required name="branch" [(ngModel)]="branch">
            <option [ngValue]="null">Selecciona</option>
            @for (b of branches(); track b.id) {
              <option [ngValue]="b.id">{{ b.nombre }}</option>
            }
          </select></label
        ><label
          >Acción<select name="operation" [(ngModel)]="assign">
            <option [ngValue]="true">Asignar</option>
            <option [ngValue]="false">Desasignar</option>
          </select></label
        ><button class="btn btn-primary" [disabled]="busy()">Aplicar</button>
      </form>
      @if (busy()) {
        <p role="status">Consultando…</p>
      }
      @if (!busy() && !products().length) {
        <p>Sin productos para esta búsqueda.</p>
      }
      @if (error()) {
        <p role="alert">{{ error() }}</p>
      }
      @if (notice()) {
        <p role="status">{{ notice() }}</p>
      }
    </article>
  </section>`,
})
export class AssignmentPage extends BranchPage {
  readonly products = signal<Named[]>([]);
  q = '';
  product: number | null = null;
  assign = true;
  ngOnInit() {
    void this.run(async () => {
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
    return this.run(() => this.load());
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
