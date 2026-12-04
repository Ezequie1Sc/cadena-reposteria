import { Component, Input, signal, inject } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { Entry } from '../commerce/models';
import { StorePage } from './common';
import { ToastService } from '../../shared/services/toast.service';
interface Refund {
  id: number;
  importe: string;
  motivo: string;
  sesion_id: number;
}
@Component({
  selector: 'dg-pos-refund',
  imports: [FormsModule],
  template: `<section class="work">
    <button class="btn" [disabled]="busy()" (click)="show()">Devoluciones de mostrador</button>
    @if (open()) {
      <form class="panel" (ngSubmit)="submit()" ngNativeValidate>
        <h3>Devolución de productos</h3>
        @for (r of prior(); track r.id) {
          <p>#{{ r.id }} · {{ peso(r.importe) }} · {{ r.motivo }}</p>
        } @empty {
          <p>Sin devoluciones registradas.</p>
        }
        @for (l of sale.detalles; track l.producto_id) {
          <label
            >{{ l.producto_nombre }} · Vendidas {{ l.cantidad
            }}<input
              [name]="'qty' + l.producto_id"
              type="number"
              min="0"
              [max]="l.cantidad"
              [(ngModel)]="amounts[l.producto_id]"
          /></label>
        }
        <div class="flow">
          <label
            >Turno abierto de la sucursal<input
              required
              type="number"
              min="1"
              name="sid"
              [(ngModel)]="sid" /></label
          ><label
            >Motivo<input
              required
              minlength="3"
              maxlength="255"
              name="reason"
              [(ngModel)]="reason" /></label
          ><label
            >Referencia de reembolso externo, si aplica<input
              name="ref"
              maxlength="255"
              [(ngModel)]="ref"
          /></label>
        </div>
        <button class="btn" [disabled]="busy()">Registrar devolución</button>
      </form>
    }
    @if (error()) {
      <p role="alert">{{ error() }}</p>
    }
  </section>`,
})
export class RefundPage extends StorePage {
  private toast = inject(ToastService);
  @Input({ required: true }) sale!: Entry;
  readonly prior = signal<Refund[]>([]);
  readonly open = signal(false);
  amounts: Record<number, number> = {};
  sid: number | null = null;
  ref = '';
  reason = '';
  private get url() {
    return '/pos/ventas/' + this.sale.id + '/devoluciones';
  }
  ngOnChanges() {
    this.open.set(false);
    this.amounts = {};
    this.prior.set([]);
    this.error.set('');
  }
  show() {
    return this.run(async () => {
      this.prior.set(await this.api.get<Refund[]>(this.url));
      this.open.set(true);
    });
  }
  submit() {
    return this.run(async () => {
      const productos = Object.entries(this.amounts)
        .filter(([, v]) => v > 0)
        .map(([id, cantidad]) => ({ producto_id: Number(id), cantidad }));
      if (!productos.length) throw Error('Indica al menos una unidad a devolver.');
      const body = {
        sesion_id: this.sid,
        productos,
        motivo: this.reason.trim(),
        ...(this.ref.trim() ? { referencia: this.ref.trim() } : {}),
      };
      const storage = 'dg.refund.' + this.auth.user()!.id + '.' + this.sale.id;
      await this.dialogs.run(
        'Confirmar devolución',
        'Se registrará el reembolso contra el turno indicado.',
        async () => {
          const raw = sessionStorage.getItem(storage);
          const op = raw ? JSON.parse(raw) : { key: crypto.randomUUID(), body };
          if (JSON.stringify(body) !== JSON.stringify(op.body))
            throw Error('Concilia el reembolso pendiente antes de modificar sus datos.');
          sessionStorage.setItem(storage, JSON.stringify(op));
          try {
            await this.api.post(this.url, body, op.key);
          } catch (e) {
            if ([404, 409, 422].includes((e as { status: number }).status))
              sessionStorage.removeItem(storage);
            throw e;
          }
          sessionStorage.removeItem(storage);
          this.toast.show(
            'success',
            'Devolución confirmada',
            'La compensación quedó registrada en caja.',
          );
        },
        'Confirmar devolución',
        true,
      );
    });
  }
}
