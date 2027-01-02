import {
  AfterViewInit,
  Component,
  DestroyRef,
  Injector,
  afterNextRender,
  computed,
  inject,
  input,
  output,
  signal,
  viewChild,
} from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import {
  AbstractControl,
  FormControl,
  FormRecord,
  ReactiveFormsModule,
  ValidatorFn,
  Validators as V,
} from '@angular/forms';
import { Api, errorMessage } from '../../core/http/api';
import { AuthService } from '../../core/auth/auth';
import { NavIcon } from '../../shared/components/icon/icon';
import { Skeleton } from '../../shared/components/feedback/feedback';
import { DgAlert } from '../../shared/ui/alert';
import { DgButton } from '../../shared/ui/button';
import { DgControl, DgField } from '../../shared/ui/forms/field';
import { DgForm } from '../../shared/ui/forms/form';
import { applyServerIssues, clearServerIssues } from '../../shared/ui/forms/server-issues';
import type { FieldMessages } from '../../shared/ui/forms/validation';
import { DgModal } from '../../shared/ui/modal';
import { CommercialApi } from './commerce-api';
import { Field, Task, actionFields } from './actions';
import {
  choiceLabel,
  fieldMessages,
  fieldNames,
  isStockIssue,
  knownIssues,
  look,
  totals,
} from './commerce-view';
import { Entry, Method, Option, Resource, human, nameOf } from './models';

/** Las mismas reglas que antes aplicaba el navegador a cada campo. */
function checks(field: Field): ValidatorFn[] {
  if (field.type === 'checkbox') return [V.requiredTrue];
  const rules: ValidatorFn[] = field.optional ? [] : [V.required];
  if (field.type === 'number') rules.push(V.min(field.min ?? 1), V.pattern(/^-?\d+$/));
  else {
    if (field.min) rules.push(V.minLength(field.min));
    if (field.max) rules.push(V.maxLength(field.max));
  }
  if (field.pattern) rules.push(V.pattern(field.pattern));
  if (field.type === 'email') rules.push(V.email);
  if (field.type === 'datetime-local')
    rules.push((c) =>
      c.value && new Date(c.value).getTime() > Date.now() ? { future: true } : null,
    );
  return rules;
}

@Component({
  selector: 'commerce-action-dialog',
  imports: [
    ReactiveFormsModule,
    NavIcon,
    Skeleton,
    DgAlert,
    DgButton,
    DgControl,
    DgField,
    DgForm,
    DgModal,
  ],
  templateUrl: './action-dialog.html',
})
export class ActionDialog implements AfterViewInit {
  readonly task = input.required<Task>();
  readonly row = input.required<Entry | null>();
  readonly resource = input.required<Resource>();
  readonly dismissed = output<void>();
  readonly saved = output<{ resource: Resource; entry: Entry }>();
  private readonly modal = viewChild.required(DgModal);
  private readonly api = inject(Api);
  private readonly commerce = inject(CommercialApi);
  private readonly injector = inject(Injector);
  private readonly destroy = inject(DestroyRef);
  readonly auth = inject(AuthService);
  /** Registro al abrir: el detalle puede recargarse mientras se cierra este diálogo. */
  readonly record = signal<Entry | null>(null);
  readonly methods = signal<Method[]>([]);
  readonly products = signal<Option[]>([]);
  readonly branches = signal<Option[]>([]);
  readonly lines = signal<{ product: Option; quantity: number }[]>([]);
  readonly fields = signal<Field[]>([]);
  readonly ready = signal(false);
  readonly busy = signal(false);
  readonly confirm = signal(false);
  readonly error = signal('');
  readonly human = human;
  readonly look = look;
  readonly choiceLabel = choiceLabel;
  readonly form = new FormRecord<FormControl>({});
  messages: Record<string, FieldMessages> = {};
  readonly product = new FormControl('', { nonNullable: true });
  readonly quantity = new FormControl<number | null>(1);
  readonly productMessages = { server: (text: unknown) => String(text) };
  private done?: { resource: Resource; entry: Entry };

  readonly subject = computed(() => {
    const row = this.record();
    return row ? nameOf(row, this.resource()) : 'Pedido de sucursal';
  });
  readonly summary = computed(() => {
    const row = this.record();
    return row ? totals(row) : null;
  });
  get values(): Record<string, string> {
    return this.form.getRawValue();
  }

  ngOnInit() {
    this.record.set(this.row());
  }
  ngAfterViewInit() {
    this.form.valueChanges
      .pipe(takeUntilDestroyed(this.destroy))
      .subscribe(() => this.syncFields());
    afterNextRender(
      () => {
        this.modal().open();
        void this.prepare();
      },
      { injector: this.injector },
    );
  }
  /** Algunos campos dependen del método de pago o del tipo de persona. */
  private syncFields() {
    const fields = actionFields(
      this.task(),
      this.record(),
      this.auth.isAdmin(),
      this.methods(),
      this.values,
    );
    const silent = { emitEvent: false };
    for (const name of Object.keys(this.form.controls))
      if (!fields.some((field) => field.name === name)) this.form.removeControl(name, silent);
    for (const field of fields) {
      const control: AbstractControl | undefined = this.form.controls[field.name];
      if (!control) {
        const added = new FormControl(field.type === 'checkbox' ? false : '', {
          validators: checks(field),
        });
        this.form.addControl(field.name, added, silent);
        this.messages[field.name] = fieldMessages(
          field,
          added,
          () => this.values['tipo_persona'] === 'MORAL',
        );
      } else if (field.name === 'rfc') {
        control.setValidators(checks(field));
        control.updateValueAndValidity(silent);
      }
    }
    this.fields.set(fields);
  }
  async prepare() {
    this.ready.set(false);
    this.error.set('');
    try {
      if (this.task().action === 'pagar') {
        const methods = await this.api.get<Method[]>('/pagos/metodos');
        this.methods.set(methods);
        if (!methods.length) throw new Error('No hay métodos de pago activos.');
      }
      if (this.task().action === 'crear-pedido') {
        const [products, branches] = await Promise.all([
          this.api.get<{ productos: Option[] }>('/productos', { solo_activos: true }),
          this.auth.isAdmin()
            ? this.api.get<{ sucursales: Option[] }>('/sucursales', { solo_activos: true })
            : Promise.resolve({ sucursales: [] }),
        ]);
        this.products.set(products.productos);
        this.branches.set(branches.sucursales);
        if (!this.auth.isAdmin() && !this.auth.user()?.sucursal_id)
          throw new Error('La cuenta no tiene una sucursal asignada.');
      }
      this.syncFields();
      // Un cambio de estado sin datos adicionales pasa directamente a la confirmación.
      this.confirm.set(!this.fields().length);
      this.ready.set(true);
      this.focus('#commerce-form [dgControl]');
    } catch (e) {
      this.error.set(errorMessage(e));
    }
  }
  private focus(selector: string) {
    afterNextRender(
      () => {
        const target = document.querySelector<HTMLElement>(selector);
        target?.focus({ preventScroll: true });
        target?.scrollIntoView({ block: 'nearest' });
      },
      { injector: this.injector },
    );
  }

  addLine() {
    this.product.updateValueAndValidity();
    this.quantity.updateValueAndValidity();
    const reject = (control: AbstractControl, server: string, field: string) => {
      control.setErrors({ server });
      control.markAsTouched();
      this.focus(field);
    };
    const product = this.products().find((p) => p.id === Number(this.product.value));
    const quantity = this.quantity.value;
    if (!product) return reject(this.product, 'Selecciona un producto.', '#order-product');
    if (this.lines().some((line) => line.product.id === product.id))
      return reject(
        this.product,
        'Este producto ya está en el pedido. Quítalo para cambiar su cantidad.',
        '#order-product',
      );
    if (this.lines().length >= 100)
      return reject(this.product, 'El pedido admite hasta 100 productos.', '#order-product');
    if (quantity === null || !Number.isInteger(quantity) || quantity < 1 || quantity > 2147483647)
      return reject(
        this.quantity,
        quantity !== null && quantity > 2147483647
          ? 'La cantidad supera el máximo permitido.'
          : 'Escribe una cantidad entera de 1 o más.',
        '#order-quantity',
      );
    this.lines.update((lines) => [...lines, { product, quantity }]);
    this.product.reset('');
    this.quantity.reset(1);
    this.focus('#order-product');
  }
  removeLine(id: number) {
    this.lines.update((lines) => lines.filter((line) => line.product.id !== id));
    this.focus('#order-product');
  }
  retry() {
    clearServerIssues(this.form);
    this.error.set('');
  }
  readonly review = () => {
    if (this.task().action === 'crear-pedido' && !this.lines().length) {
      this.product.setErrors({ server: 'Agrega al menos un producto al pedido.' });
      this.product.markAsTouched();
      this.focus('#order-product');
      return;
    }
    this.error.set('');
    this.confirm.set(true);
    this.focus('.trade-review');
  };
  edit() {
    this.confirm.set(false);
    this.error.set('');
    this.focus('#commerce-form [dgControl]');
  }
  cancel() {
    return this.modal().close();
  }
  finish() {
    if (this.done) this.saved.emit(this.done);
    else this.dismissed.emit();
  }
  shown(field: Field) {
    const value = this.values[field.name];
    if (field.type === 'checkbox') return 'Verificado';
    if (field.name === 'sucursal_id')
      return this.branches().find((b) => b.id === Number(value))?.nombre ?? '#' + value;
    const choice = field.choices?.find((option) => option.value === value);
    if (choice) return choiceLabel(choice.value, choice.label);
    return field.type === 'datetime-local'
      ? new Date(value).toLocaleString('es-MX', { dateStyle: 'medium', timeStyle: 'short' })
      : value;
  }
  async submit() {
    if (this.busy() || !this.confirm()) return;
    this.busy.set(true);
    this.error.set('');
    const task = this.task(),
      row = this.record();
    let resource = this.resource();
    const fields: Record<string, string | number> = {};
    for (const f of this.fields()) {
      const value = this.values[f.name];
      if (f.type === 'checkbox' || !value) continue;
      fields[f.name] =
        f.type === 'number'
          ? Number(value)
          : f.type === 'datetime-local'
            ? new Date(value).toISOString()
            : String(value).trim();
    }
    try {
      let entry: Entry;
      switch (task.action) {
        case 'crear-pedido': {
          resource = 'pedidos';
          const sucursal_id = this.auth.isAdmin()
            ? Number(fields['sucursal_id'])
            : this.auth.user()?.sucursal_id;
          entry = await this.commerce.create(resource, {
            ...fields,
            sucursal_id,
            productos: this.lines().map((l) => ({
              producto_id: l.product.id,
              cantidad: l.quantity,
            })),
          });
          break;
        }
        case 'pagar':
          resource = 'pagos';
          entry = await this.commerce.create(resource, {
            ...fields,
            [this.resource() === 'pedidos' ? 'pedido_id' : 'venta_id']: row!.id,
            monto: row!.total,
          });
          break;
        case 'facturar':
          resource = 'facturas';
          entry = await this.commerce.create(resource, {
            ...fields,
            venta_id: row!.id,
            cliente_id: row!.cliente_id ?? Number(fields['cliente_id']),
          });
          break;
        case 'cancelar-venta':
          entry = await this.api.post<Entry>('/ventas/' + row!.id + '/cancelar', fields);
          break;
        default:
          entry = await this.api.patch<Entry>('/' + resource + '/' + row!.id + '/estado', {
            ...fields,
            estado: task.target,
          });
      }
      this.done = { resource, entry };
    } catch (e) {
      this.fail(e);
    } finally {
      this.busy.set(false);
    }
    if (this.done)
      setTimeout(() => afterNextRender(() => void this.cancel(), { injector: this.injector }));
  }
  /** Un rechazo con campo responsable vuelve al formulario. Nada de lo escrito se pierde. */
  private fail(error: unknown) {
    const notice = isStockIssue(error)
      ? errorMessage(error)
      : applyServerIssues(this.form, error, fieldNames, knownIssues);
    this.error.set(notice);
    if (this.form.invalid) {
      this.confirm.set(false);
      // Al volver a mostrarse, los campos se validan de nuevo: el error se asigna después.
      afterNextRender(
        () => {
          applyServerIssues(this.form, error, fieldNames, knownIssues);
          this.focus('#commerce-form [aria-invalid="true"]');
        },
        { injector: this.injector },
      );
    } else this.focus('#commerce-notice');
  }
}
