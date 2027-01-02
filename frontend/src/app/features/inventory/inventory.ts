import { ActivatedRoute } from '@angular/router';
import { EmptyState, Skeleton } from '../../shared/components/feedback/feedback';
import { DatePipe } from '@angular/common';
import { Component, ViewEncapsulation, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { AuthService } from '../../core/auth/auth';
import { errorMessage } from '../../core/http/api';
import { InventoryApi } from './inventory-api';
import { InventoryEditor } from './inventory-editor';
import { MovementHistory } from './movement-history';
import { DgAlert } from '../../shared/ui/alert';
import { DgBadge } from '../../shared/ui/badge';
import { DgButton } from '../../shared/ui/button';
import { DgControl, DgField } from '../../shared/ui/forms/field';
import { DgPagination } from '../../shared/ui/pagination';
import { NavIcon } from '../../shared/components/icon/icon';
import { badge } from './inventory-view';
import {
  Inventory,
  NamedRecord,
  Operation,
  Product,
  actionLabels,
  isLowStock,
  mayOperate,
} from './inventory.models';

@Component({
  standalone: true,
  selector: 'app-inventory',
  imports: [
    EmptyState,
    Skeleton,
    NavIcon,
    DatePipe,
    FormsModule,
    InventoryEditor,
    MovementHistory,
    DgAlert,
    DgBadge,
    DgButton,
    DgControl,
    DgField,
    DgPagination,
  ],
  templateUrl: './inventory.html',
  // La biblioteca visual se carga con este módulo diferido y no pesa en el arranque.
  styleUrls: [
    '../../../styles/design-system.css',
    '../admin/catalog/catalog.css',
    './inventory.css',
  ],
  encapsulation: ViewEncapsulation.None,
})
export class InventoryPage {
  readonly auth = inject(AuthService);
  private readonly api = inject(InventoryApi);
  readonly inventories = signal<Inventory[]>([]);
  readonly productList = signal<Product[]>([]);
  readonly branchList = signal<NamedRecord[]>([]);
  readonly products = computed(() => new Map(this.productList().map((p) => [p.id, p])));
  readonly branches = computed(() => new Map(this.branchList().map((b) => [b.id, b])));
  readonly search = signal('');
  readonly branch = signal<number | null>(
    this.auth.isAdmin()
      ? Number(inject(ActivatedRoute).snapshot.queryParamMap.get('sucursal')) || null
      : (this.auth.user()?.sucursal_id ?? null),
  );
  readonly low = signal(false);
  readonly page = signal(0);
  readonly total = signal(0);
  paginate(page: number) {
    this.page.set(page);
    void this.load();
  }
  readonly pageSize = 15;
  readonly loading = signal(true);
  readonly error = signal('');
  readonly selected = signal<Inventory | null>(null);
  readonly detailId = signal<number | null>(null);
  readonly detailLoading = signal(false);
  readonly detailError = signal('');
  readonly revision = signal(0);
  readonly action = signal<Operation | null>(null);
  readonly badge = badge;
  readonly labels = actionLabels;
  private listRequest = 0;
  private detailRequest = 0;

  readonly filtered = computed(() => {
    const query = this.search().trim().toLocaleLowerCase('es');
    const branch = this.branch();
    const items = this.inventories();
    return items.filter((item) => {
      const p = this.products().get(item.producto_id);
      const title = `${p?.nombre ?? ''} ${p?.sku ?? ''} ${item.producto_id}`.toLocaleLowerCase(
        'es',
      );
      return (
        (!branch || item.sucursal_id === branch) &&
        (!this.low() || isLowStock(item)) &&
        title.includes(query)
      );
    });
  });
  readonly visible = computed(() => this.filtered());
  readonly range = computed(() => {
    const first = this.page() * this.pageSize;
    return `${first + 1}–${Math.min(first + this.pageSize, this.total())} de ${this.total()}`;
  });
  readonly narrowed = computed(
    () => !!this.search().trim() || this.low() || (this.auth.isAdmin() && !!this.branch()),
  );
  readonly pageCount = computed(() => Math.ceil(this.total() / this.pageSize));
  readonly actions = computed(() => {
    const actor = this.auth.user();
    const item = this.selected();
    if (!actor || !item) return [];
    const active =
      this.products().get(item.producto_id)?.activo &&
      this.branches().get(item.sucursal_id)?.activo;
    const options: Operation[] = active
      ? ['entradas', 'salidas', 'ajustes', 'traspasos', 'minimo']
      : ['minimo'];
    return options.filter((action) => mayOperate(action, actor.rol_id, actor.sucursal_id, item));
  });

  productName(row: Inventory) {
    return this.products().get(row.producto_id)?.nombre || 'Producto #' + row.producto_id;
  }
  branchName(row: Inventory) {
    return this.branches().get(row.sucursal_id)?.nombre || 'Sucursal #' + row.sucursal_id;
  }
  clearFilters() {
    this.search.set('');
    this.low.set(false);
    if (this.auth.isAdmin()) this.branch.set(null);
    this.paginate(0);
  }

  ngOnInit() {
    void this.load();
  }
  ngOnDestroy() {
    ++this.listRequest;
    ++this.detailRequest;
  }

  async load() {
    const request = ++this.listRequest;
    this.loading.set(true);
    this.error.set('');
    try {
      const catalog = await this.api.catalog(
        this.auth.isAdmin(),
        this.page() * this.pageSize,
        this.pageSize,
        this.branch(),
        this.low(),
      );
      if (request !== this.listRequest) return;
      this.total.set(catalog.total);
      this.inventories.set(catalog.entries);
      this.productList.set(catalog.products);
      this.branchList.set(catalog.branches);
      this.page.set(Math.min(this.page(), Math.max(0, this.pageCount() - 1)));
    } catch (error) {
      if (request === this.listRequest) this.error.set(errorMessage(error));
    } finally {
      if (request === this.listRequest) this.loading.set(false);
    }
  }

  async open(id: number) {
    const request = ++this.detailRequest;
    this.detailId.set(id);
    this.selected.set(null);
    this.action.set(null);
    this.detailLoading.set(true);
    this.detailError.set('');
    try {
      const item = await this.api.get(id);
      if (request === this.detailRequest) this.selected.set(item);
    } catch (error) {
      if (request === this.detailRequest) this.detailError.set(errorMessage(error));
    } finally {
      if (request === this.detailRequest) this.detailLoading.set(false);
    }
  }

  list() {
    ++this.detailRequest;
    this.detailId.set(null);
    this.selected.set(null);
    this.detailError.set('');
    this.action.set(null);
    void this.load();
  }

  async saved(updated: Inventory) {
    this.action.set(null);
    this.selected.set(updated);
    this.detailId.set(updated.id);
    this.revision.update((n) => n + 1);
    await this.load();
  }

  cancelEdit(attempted: boolean) {
    this.action.set(null);
    // Sin envíos no hay nada que volver a consultar.
    if (!attempted) return;
    if (this.detailId()) void this.open(this.detailId()!);
    void this.load();
  }
}
