import { Component, Injector, Input, afterNextRender, inject, output, signal } from '@angular/core';
import { FormControl, FormGroup, ReactiveFormsModule, Validators as V } from '@angular/forms';
import { Entry } from '../commerce/models';
import { fieldNames, knownIssues } from '../commerce/commerce-view';
import { NavIcon } from '../../shared/components/icon/icon';
import { Skeleton } from '../../shared/components/feedback/feedback';
import { DgAlert } from '../../shared/ui/alert';
import { DgButton } from '../../shared/ui/button';
import { DgControl, DgField } from '../../shared/ui/forms/field';
import { DgForm } from '../../shared/ui/forms/form';
import { applyServerIssues, clearServerIssues } from '../../shared/ui/forms/server-issues';
import { StorePage } from './common';

interface Refund {
  id: number;
  importe: string;
  motivo: string;
  sesion_id: number;
}

@Component({
  selector: 'dg-pos-refund',
  imports: [ReactiveFormsModule, NavIcon, Skeleton, DgAlert, DgButton, DgControl, DgField, DgForm],
  template: `<section aria-label="Devoluciones">
    <div class="trade-head">
      <h3 class="trade-title">Devoluciones</h3>
      @if (!open()) {
        <button type="button" dgButton="secondary" [busy]="loading()" (click)="show()">
          Devoluciones de mostrador
        </button>
      }
    </div>
    @if (loading()) {
      <dg-skeleton shape="form" [rows]="2" label="Cargando devoluciones" />
    }
    @if (error()) {
      <div class="catalog-notice trade-refund-error" tabindex="-1">
        <dg-alert tone="negative">{{ error() }}</dg-alert>
      </div>
    }
    @if (open()) {
      <div class="trade-refund catalog-view">
        @if (prior().length) {
          <ul class="trade-lines" aria-label="Devoluciones registradas">
            @for (r of prior(); track r.id) {
              <li>
                <span
                  >Devolución #{{ r.id }}<small>{{ r.motivo }}</small></span
                >
                <strong>{{ peso(r.importe) }}</strong>
              </li>
            }
          </ul>
        } @else {
          <p class="trade-quiet">Sin devoluciones registradas.</p>
        }
        <form [formGroup]="form" [dgForm]="submit" (failed)="fail($event)" novalidate>
          <div class="dg-section" formGroupName="cantidades">
            <h3><dg-icon name="cake" [size]="18" />Unidades a devolver</h3>
            <div class="dg-grid">
              @for (l of sale.detalles; track l.producto_id) {
                <dg-field
                  [label]="l.producto_nombre || 'Producto #' + l.producto_id"
                  [hint]="'Vendidas: ' + l.cantidad"
                  [messages]="{
                    min: 'Usa 0 o más unidades.',
                    max: 'Solo se vendieron ' + l.cantidad + '.',
                    pattern: 'Usa un número entero, sin decimales.',
                  }"
                  ><input
                    dgControl
                    type="number"
                    inputmode="numeric"
                    placeholder="0"
                    [formControlName]="'' + l.producto_id"
                /></dg-field>
              }
            </div>
          </div>
          <div class="dg-section">
            <h3><dg-icon name="payment" [size]="18" />Reembolso</h3>
            <div class="dg-grid">
              <dg-field
                label="Turno abierto de la sucursal"
                icon="pos"
                hint="ID del turno, disponible en Cajas."
                [messages]="{
                  required: 'Ingresa el ID del turno abierto.',
                  min: 'Usa un ID mayor que 0.',
                  pattern: 'Usa un número entero, sin decimales.',
                }"
                ><input
                  dgControl
                  type="number"
                  inputmode="numeric"
                  autocomplete="off"
                  formControlName="sesion_id"
              /></dg-field>
              <dg-field
                label="Referencia de reembolso externo"
                icon="ticket"
                mark="optional"
                hint="Solo si la venta no se cobró en efectivo."
                ><input dgControl maxlength="255" autocomplete="off" formControlName="referencia"
              /></dg-field>
              <dg-field
                class="dg-wide"
                label="Motivo"
                [messages]="{ required: 'Explica el motivo de la devolución.' }"
                ><input dgControl maxlength="255" autocomplete="off" formControlName="motivo"
              /></dg-field>
            </div>
          </div>
          <div class="trade-actions trade-tools">
            <button type="submit" dgButton="danger" [busy]="busy()" (click)="retry()">
              Registrar devolución
            </button>
            <button type="button" dgButton="secondary" [disabled]="busy()" (click)="hide()">
              Ocultar formulario
            </button>
          </div>
        </form>
      </div>
    }
  </section>`,
})
export class RefundPage extends StorePage {
  private readonly injector = inject(Injector);
  @Input({ required: true }) sale!: Entry;
  readonly prior = signal<Refund[]>([]);
  readonly open = signal(false);
  readonly loading = signal(false);
  readonly saved = output<void>();
  form = this.build();

  private build() {
    return new FormGroup({
      cantidades: new FormGroup<Record<string, FormControl<number | null>>>(
        Object.fromEntries(
          (this.sale?.detalles ?? []).map((line) => [
            line.producto_id,
            new FormControl<number | null>(null, [
              V.min(0),
              V.max(line.cantidad),
              V.pattern(/^-?\d+$/),
            ]),
          ]),
        ),
      ),
      sesion_id: new FormControl<number | null>(null, [V.required, V.min(1), V.pattern(/^-?\d+$/)]),
      motivo: new FormControl('', {
        nonNullable: true,
        validators: [V.required, V.minLength(3), V.maxLength(255)],
      }),
      referencia: new FormControl('', { nonNullable: true, validators: V.maxLength(255) }),
    });
  }
  private get url() {
    return '/pos/ventas/' + this.sale.id + '/devoluciones';
  }
  ngOnChanges() {
    this.open.set(false);
    this.form = this.build();
    this.prior.set([]);
    this.error.set('');
  }
  async show() {
    this.loading.set(true);
    await this.run(async () => {
      this.prior.set(await this.api.get<Refund[]>(this.url));
      this.open.set(true);
    });
    this.loading.set(false);
  }
  hide() {
    this.open.set(false);
    this.error.set('');
  }
  retry() {
    clearServerIssues(this.form);
    this.error.set('');
  }
  fail(error: unknown) {
    this.error.set(applyServerIssues(this.form, error, fieldNames, knownIssues));
    if (this.error())
      afterNextRender(
        () => {
          const notice = document.querySelector<HTMLElement>('.trade-refund-error');
          notice?.focus({ preventScroll: true });
          notice?.scrollIntoView({ block: 'nearest' });
        },
        { injector: this.injector },
      );
  }
  readonly submit = async () => {
    if (this.busy()) return;
    const value = this.form.getRawValue();
    const productos = Object.entries(value.cantidades)
      .filter(([, v]) => v !== null && v > 0)
      .map(([id, cantidad]) => ({ producto_id: Number(id), cantidad }));
    if (!productos.length) throw Error('Indica al menos una unidad a devolver.');
    const body = {
      sesion_id: value.sesion_id,
      productos,
      motivo: value.motivo.trim(),
      ...(value.referencia.trim() ? { referencia: value.referencia.trim() } : {}),
    };
    const names = new Map(
      (this.sale.detalles ?? []).map((line) => [line.producto_id, line.producto_nombre]),
    );
    const storage = 'dg.refund.' + this.auth.user()!.id + '.' + this.sale.id;
    let failure: unknown;
    this.busy.set(true);
    try {
      await this.dialogs.run(
        'Confirmar devolución',
        [
          'Se registrará el reembolso contra el turno #' + body.sesion_id + '.',
          ...productos.map(
            (line) =>
              line.cantidad +
              ' × ' +
              (names.get(line.producto_id) ?? 'Producto #' + line.producto_id),
          ),
          'Motivo: ' + body.motivo,
        ].join('\n'),
        async () => {
          try {
            await this.register(storage, body);
          } catch (error) {
            // La confirmación se cierra y el error aparece junto a los datos que lo resuelven.
            failure = error;
          }
        },
        'Confirmar devolución',
        true,
      );
      if (failure) throw failure;
    } finally {
      this.busy.set(false);
    }
  };
  private async register(storage: string, body: object) {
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
    this.open.set(false);
    this.saved.emit();
  }
}
