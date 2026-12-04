import { Injectable, inject } from '@angular/core';
import { Api } from '../../core/http/api';
import type { Inventory, Movement, NamedRecord, Operation, Product } from './inventory.models';

@Injectable({ providedIn: 'root' })
export class InventoryApi {
  private readonly api = inject(Api);

  async catalog(
    admin: boolean,
    offset: number,
    limit: number,
    branch: number | null,
    low: boolean,
  ) {
    const params = { solo_activos: !admin };
    const [products, branches, entries] = await Promise.all([
      this.api.get<{ productos: Product[] }>('/productos', params),
      this.api.get<{ sucursales: NamedRecord[] }>('/sucursales', params),
      this.api.get<{ total: number; inventarios: Inventory[] }>('/inventarios', {
        offset,
        limit,
        sucursal_id: branch,
        solo_bajo_stock: low,
      }),
    ]);
    const ids = new Set(products.productos.map((p) => p.id));
    const missing = [...new Set(entries.inventarios.map((r) => r.producto_id))].filter(
      (id) => !ids.has(id),
    );
    const extra = await Promise.all(missing.map((id) => this.api.get<Product>('/productos/' + id)));
    return {
      total: entries.total ?? entries.inventarios.length,
      products: [...products.productos, ...extra],
      branches: branches.sucursales,
      entries: entries.inventarios,
    };
  }

  searchProducts(busqueda: string) {
    return this.api.get<{ productos: Product[] }>('/productos', { busqueda, limit: 50 });
  }
  get(id: number) {
    return this.api.get<Inventory>(`/inventarios/${id}`);
  }

  history(id: number, limit: number, offset: number) {
    return this.api.get<{ movimientos: Movement[] }>(`/inventarios/${id}/movimientos`, {
      limit,
      offset,
    });
  }

  apply(
    action: Operation,
    id: number | undefined,
    body: Record<string, number | string>,
    key: string,
  ) {
    if (action === 'alta') return this.api.post<Inventory>('/inventarios', body);
    if (!id) throw new Error('Selecciona un registro de inventario.');
    const path = `/inventarios/${id}`;
    if (action === 'minimo') return this.api.patch<Inventory>(path, body);
    const tipos = {
      entradas: 'entrada',
      salidas: 'salida',
      ajustes: 'ajuste',
      traspasos: 'traspaso',
    };
    return this.api
      .post('/inventario-operativo/' + id + '/movimiento', { ...body, tipo: tipos[action] }, key)
      .then(() => this.get(id));
  }
}
