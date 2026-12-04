import { inject, Injectable } from '@angular/core';
import { HttpClient, HttpEventType, HttpResponse } from '@angular/common/http';
import { firstValueFrom, filter, tap } from 'rxjs';
import { Api } from '../../core/http/api';
import { API_BASE } from '../../core/config/api-config';

export interface Choice {
  id: number;
  nombre: string;
  activo: boolean;
}
export interface Identity {
  nombre: string;
  logotipo: string | null;
  color: string;
  mensaje: string;
  firma: string;
  contacto: string;
}
export interface ProductInput {
  nombre: string;
  categoria_id: number;
  precio: string;
  descripcion: string | null;
  inventarios: { sucursal_id: number; existencias_iniciales: number; stock_minimo: number }[];
}
export interface Photo {
  imagen_id: number;
  producto_id: number;
  url: string;
}
export interface Created {
  producto: { id: number; sku: string; nombre: string };
  inventarios: { id: number; sucursal_id: number; cantidad: number; stock_minimo: number }[];
}
@Injectable({ providedIn: 'root' })
export class AdministrationApi {
  private api = inject(Api);
  private http = inject(HttpClient);
  private base = inject(API_BASE);
  branches() {
    return this.api
      .get<{ sucursales: Choice[] }>('/sucursales', { solo_activos: true })
      .then((v) => v.sucursales);
  }
  categories() {
    return this.api
      .get<{ categorias: Choice[] }>('/categorias', { solo_activos: true })
      .then((v) => v.categorias);
  }
  createProduct(body: ProductInput, key: string) {
    return this.api.post<Created>('/administracion/productos', body, key);
  }
  async upload<T extends Photo>(
    path: string,
    file: File,
    key: string,
    progress: (n: number | null) => void,
    data?: ProductInput,
  ) {
    const body = new FormData();
    body.set('archivo', file);
    if (data) body.set('datos', JSON.stringify(data));
    const result = await firstValueFrom(
      this.http
        .request<T>(data ? 'POST' : 'PUT', this.base + path, {
          body,
          headers: { 'Idempotency-Key': key },
          observe: 'events',
          reportProgress: true,
        })
        .pipe(
          tap((e) => {
            if (e.type === HttpEventType.UploadProgress)
              progress(e.total ? Math.round((100 * e.loaded) / e.total) : null);
          }),
          filter((e): e is HttpResponse<T> => e.type === HttpEventType.Response),
        ),
    );
    if (!result.body) throw new Error('La API no devolvió el recibo de la fotografía.');
    this.api.changed.update((n) => n + 1);
    return result.body;
  }
  removePhoto(id: number, image: number) {
    return this.api.remove('/administracion/productos/' + id + '/imagenes/' + image);
  }
  identity() {
    return this.api.get<Identity | null>('/administracion/identidad');
  }
  saveIdentity(body: Identity) {
    return firstValueFrom(this.http.put<Identity>(this.base + '/administracion/identidad', body));
  }
}
