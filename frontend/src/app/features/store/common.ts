import { inject, signal } from '@angular/core';
import { Api, errorMessage } from '../../core/http/api';
import { AuthService } from '../../core/auth/auth';
import { DialogService } from '../../shared/services/dialog';
export interface Named {
  id: number;
  nombre: string;
}
export interface Shift {
  id: number;
  caja_id: number;
  estado: string;
  fondo: string;
  contado: string | null;
  esperado_cierre: string | null;
  apertura?: string;
  cierre?: string | null;
}
export interface Item extends Named {
  sku: string;
  cantidad: number;
  precio: string;
  categoria_id: number;
}
export interface Order {
  id: number;
  numero_pedido: string;
  estado: string;
  total: string;
}
export interface Tracking {
  pedido_id: number;
  folio: string;
  estado: string;
  estado_pago: string;
  modalidad: string;
  metodo: string;
  productos: { producto_id: number; nombre: string; cantidad: number }[];
  historial: { estado: string; created_at: string }[];
  domicilio: Record<string, string> | null;
  ticket_id: number | null;
  total: string;
  envio: string;
  cambio: string | null;
}
const mx = new Intl.NumberFormat('es-MX', { style: 'currency', currency: 'MXN' });
export abstract class StorePage {
  readonly api = inject(Api);
  readonly auth = inject(AuthService);
  readonly dialogs = inject(DialogService);
  readonly busy = signal(false);
  readonly error = signal('');
  readonly notice = signal('');
  readonly peso = (v: string | number) => mx.format(Number(v));
  async run(action: () => Promise<void>) {
    if (this.busy()) return;
    this.busy.set(true);
    this.error.set('');
    try {
      await action();
    } catch (e) {
      this.error.set(errorMessage(e));
    } finally {
      this.busy.set(false);
    }
  }
}
