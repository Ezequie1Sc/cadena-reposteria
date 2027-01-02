import {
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
import { HttpErrorResponse } from '@angular/common/http';
import { FormControl, FormGroup, ReactiveFormsModule, Validators as V } from '@angular/forms';
import { AuthService } from '../../core/auth/auth';
import { errorMessage } from '../../core/http/api';
import { NavIcon } from '../../shared/components/icon/icon';
import { DialogService } from '../../shared/services/dialog';
import { ToastService } from '../../shared/services/toast.service';
import { DgAlert } from '../../shared/ui/alert';
import { DgButton } from '../../shared/ui/button';
import { DgControl, DgField } from '../../shared/ui/forms/field';
import { DgForm } from '../../shared/ui/forms/form';
import { applyServerIssues, clearServerIssues } from '../../shared/ui/forms/server-issues';
import { DgModal } from '../../shared/ui/modal';
import { WriteState } from '../administration/task-state';
import { textIcon } from '../admin/catalog/icons';
import { InventoryApi } from './inventory-api';
import {
  Inventory,
  NamedRecord,
  Operation,
  Product,
  actionLabels,
  mayOperate,
  validQuantity,
} from './inventory.models';
import { actionViews, fieldNames, knownIssues, quantityIssue, units } from './inventory-view';

@Component({
  selector: 'app-inventory-editor',
  imports: [ReactiveFormsModule, NavIcon, DgAlert, DgButton, DgControl, DgField, DgForm, DgModal],
  templateUrl: './inventory-editor.html',
})
export class InventoryEditor {
  readonly action = input.required<Operation>();
  readonly item = input<Inventory | null>(null);
  readonly inventories = input.required<Inventory[]>();
  readonly branches = input.required<NamedRecord[]>();
  readonly products = input.required<Product[]>();
  /** Indica si se llegó a enviar algo, para volver a consultar las existencias. */
  readonly close = output<boolean>();
  readonly saved = output<Inventory>();
  readonly labels = actionLabels;
  readonly view = computed(() => actionViews[this.action()]);
  readonly textIcon = textIcon;
  readonly amount = signal<number | null>(null);
  readonly branch = signal<number | null>(null);
  readonly product = signal<number | null>(null);
  readonly reason = signal('');
  readonly busy = signal(false);
  readonly uncertain = signal(false);
  readonly error = signal('');
  private intent = new WriteState();
  private readonly auth = inject(AuthService);
  private readonly api = inject(InventoryApi);
  private readonly dialog = inject(DialogService);
  private readonly toast = inject(ToastService);
  private readonly injector = inject(Injector);
  private readonly destroy = inject(DestroyRef);
  private readonly modal = viewChild.required(DgModal);
  private attempted = false;
  private updated?: Inventory;

  /** Los controles llevan el nombre del dato en la API para ubicar sus errores. */
  form = new FormGroup<Record<string, FormControl>>({});
  readonly branchKey = computed(() =>
    this.action() === 'traspasos' ? 'sucursal_destino_id' : 'sucursal_id',
  );
  readonly messages = {
    branch: { required: 'Selecciona una sucursal.' },
    product: {
      required: 'Busca un producto y elígelo de la lista.',
      pick: 'Elige un producto de la lista de resultados.',
    },
    amount: {
      quantity: () => quantityIssue(this.action(), this.amount(), this.item()?.cantidad ?? 0),
    },
    reason: {
      required: 'Explica por qué se corrigen las existencias.',
      blank: 'Explica el motivo. No uses solo espacios.',
      maxlength: 'El motivo admite hasta 255 caracteres.',
    },
  };

  readonly destinations = computed(() => {
    const item = this.item();
    if (!item) return [];
    return this.branches().filter((b) => b.activo && b.id !== item.sucursal_id);
  });

  // Buscador de productos
  readonly matches = signal<Product[] | null>(null);
  readonly searching = signal(false);
  readonly searchError = signal('');
  readonly listOpen = signal(false);
  readonly active = signal(0);
  private searchTimer?: ReturnType<typeof setTimeout>;
  private searchId = 0;
  readonly availableProducts = computed(() => {
    const existing = new Set(
      this.inventories()
        .filter((row) => row.sucursal_id === this.branch())
        .map((row) => row.producto_id),
    );
    return (this.matches() ?? this.products()).filter((p) => p.activo && !existing.has(p.id));
  });
  readonly itemName = computed(() => {
    const item = this.item();
    if (!item) return '';
    const product = this.products().find((p) => p.id === item.producto_id);
    const branch = this.branches().find((b) => b.id === item.sucursal_id);
    return `${product?.nombre ?? 'Producto #' + item.producto_id} · ${branch?.nombre ?? 'Sucursal #' + item.sucursal_id}`;
  });

  readonly chosen = computed(() =>
    [...(this.matches() ?? []), ...this.products()].find((p) => p.id === this.product()),
  );
  typeProduct(text: string) {
    const control = this.form.controls['producto_id'];
    this.product.set(null);
    control.setValue(text, { emitModelToViewChange: false });
    // Mientras se busca todavía no hay un error que mostrar.
    control.markAsPristine();
    control.markAsUntouched();
    this.active.set(0);
    this.listOpen.set(true);
    this.searchError.set('');
    clearTimeout(this.searchTimer);
    ++this.searchId;
    const query = text.trim();
    this.searching.set(!!query);
    if (!query) this.matches.set(null);
    else this.searchTimer = setTimeout(() => void this.findProducts(), 300);
  }
  async findProducts() {
    const request = ++this.searchId;
    this.searching.set(true);
    this.searchError.set('');
    try {
      const query = String(this.form.controls['producto_id'].value).trim();
      const { productos } = await this.api.searchProducts(query);
      if (request === this.searchId) this.matches.set(productos);
    } catch (e) {
      if (request === this.searchId) this.searchError.set(errorMessage(e));
    } finally {
      if (request === this.searchId) this.searching.set(false);
    }
  }
  pickProduct(product: Product) {
    this.product.set(product.id);
    this.form.controls['producto_id'].setValue(product.nombre);
    this.listOpen.set(false);
  }
  changeProduct(input: HTMLInputElement) {
    this.form.controls['producto_id'].setValue('');
    this.typeProduct('');
    input.focus();
  }
  productKey(event: KeyboardEvent) {
    const list = this.availableProducts();
    if (event.key === 'Enter') {
      // Enter elige un producto. Nunca envía el formulario.
      event.preventDefault();
      const product = this.listOpen() && !this.searching() ? list[this.active()] : undefined;
      if (product) this.pickProduct(product);
    } else if (event.key === 'Escape' && this.listOpen()) {
      event.preventDefault();
      event.stopPropagation();
      this.listOpen.set(false);
    } else if (list.length && (event.key === 'ArrowDown' || event.key === 'ArrowUp')) {
      event.preventDefault();
      if (this.listOpen()) {
        const step = event.key === 'ArrowDown' ? 1 : -1;
        this.active.update((index) => (index + step + list.length) % list.length);
      } else this.listOpen.set(true);
      afterNextRender(
        () =>
          document
            .getElementById('inv-product-' + this.active())
            ?.scrollIntoView({ block: 'nearest' }),
        { injector: this.injector },
      );
    }
  }
  leaveProduct(event: FocusEvent) {
    const box = event.currentTarget as HTMLElement;
    if (!box.contains(event.relatedTarget as Node | null)) this.listOpen.set(false);
  }

  /** Resultado estimado con las existencias consultadas. */
  readonly balance = computed(() => {
    const item = this.item();
    if (!item) return [];
    const action = this.action();
    const amount = this.amount();
    const ready = validQuantity(action, amount, item.cantidad);
    const current = { label: 'Existencias actuales', value: units(item.cantidad) };
    if (action === 'minimo')
      return [current, { label: 'Mínimo actual', value: units(item.stock_minimo) }];
    const result = this.result();
    return [
      current,
      {
        label: 'Resultado estimado',
        value: ready && result !== null ? units(result) : '—',
        low: ready && result !== null && result <= item.stock_minimo,
      },
    ];
  });
  private result() {
    const amount = this.amount();
    const available = this.item()?.cantidad ?? 0;
    if (amount === null) return null;
    switch (this.action()) {
      case 'entradas':
        return available + amount;
      case 'salidas':
      case 'traspasos':
        return available - amount;
      case 'ajustes':
        return amount;
      default:
        return null;
    }
  }

  ngOnInit() {
    const item = this.item();
    const action = this.action();
    if (action === 'minimo') this.amount.set(item?.stock_minimo ?? 0);
    if (action === 'alta') this.amount.set(0);
    const add = <T>(key: string, control: FormControl<T>, sync: (value: T) => void) => {
      this.form.addControl(key, control);
      control.valueChanges.pipe(takeUntilDestroyed(this.destroy)).subscribe(sync);
    };
    if (action === 'alta' || action === 'traspasos')
      add(this.branchKey(), new FormControl<number | null>(null, V.required), (value) =>
        this.chooseBranch(value),
      );
    if (action === 'alta')
      this.form.addControl(
        'producto_id',
        new FormControl({ value: '', disabled: true }, [
          V.required,
          () =>
            this.availableProducts().some((p) => p.id === this.product()) ? null : { pick: true },
        ]),
      );
    add(
      this.view().amount,
      new FormControl<number | null>(this.amount(), [
        // Marca el campo como obligatorio. El texto lo decide la regla de cantidad.
        (c) => (validQuantity(action, c.value, item?.cantidad ?? 0) ? null : { quantity: true }),
      ]),
      (value) => this.amount.set(value),
    );
    if (action !== 'alta' && action !== 'minimo')
      add(
        'motivo',
        new FormControl('', {
          nonNullable: true,
          validators: [
            V.maxLength(255),
            ...(action === 'ajustes'
              ? [
                  V.required,
                  (c: { value: string }) => (c.value && !c.value.trim() ? { blank: true } : null),
                ]
              : []),
          ],
        }),
        (value) => this.reason.set(value),
      );
    this.destroy.onDestroy(() => {
      clearTimeout(this.searchTimer);
      ++this.searchId;
    });
    afterNextRender(() => this.modal().open(), { injector: this.injector });
  }
  private chooseBranch(value: number | null) {
    this.branch.set(value);
    const product = this.form.controls['producto_id'];
    if (!product) return;
    this.product.set(null);
    this.matches.set(null);
    product.reset('');
    if (value) product.enable();
    else product.disable();
  }

  private payload(): Record<string, number | string> {
    const amount = this.amount()!;
    const body: Record<string, number | string> = {};
    if (this.reason().trim()) body['motivo'] = this.reason().trim();
    switch (this.action()) {
      case 'alta':
        return { sucursal_id: this.branch()!, producto_id: this.product()!, stock_minimo: amount };
      case 'minimo':
        return { stock_minimo: amount };
      case 'ajustes':
        return { ...body, cantidad_final: amount };
      case 'traspasos':
        return { ...body, cantidad: amount, sucursal_destino_id: this.branch()! };
      default:
        return { ...body, cantidad: amount };
    }
  }

  explanation(): string {
    const amount = this.amount();
    const available = this.item()?.cantidad ?? 0;
    if (amount === null) return '';
    switch (this.action()) {
      case 'alta': {
        const name = this.products().find((p) => p.id === this.product())?.nombre ?? 'El producto';
        const branch =
          this.branches().find((b) => b.id === this.branch())?.nombre ?? 'la sucursal seleccionada';
        return `${name} comenzará con 0 unidades y mínimo de ${amount} en ${branch}.`;
      }
      case 'minimo':
        return `Se marcará stock bajo cuando haya ${amount} unidades o menos.`;
      case 'ajustes':
        return `Las existencias pasarán de ${available} a ${amount} unidades.`;
      case 'entradas':
        return `Se agregarán ${amount} unidades a las existencias.`;
      case 'salidas':
        return `Se retirarán ${amount} unidades de las existencias.`;
      case 'traspasos': {
        const branch = this.branches().find((b) => b.id === this.branch());
        return `Se retirarán ${amount} unidades del origen y se agregarán a ${branch?.nombre ?? 'la sucursal destino'}.`;
      }
    }
  }

  /** Texto de la confirmación: qué registro cambia, cómo y por qué. */
  private review() {
    const result = this.result();
    const change =
      result !== null && this.action() !== 'ajustes'
        ? `Existencias: ${this.item()!.cantidad} → ${result}.`
        : '';
    const reason = this.reason().trim();
    return [this.itemName(), this.explanation(), change, reason && 'Motivo: ' + reason]
      .filter(Boolean)
      .join('\n');
  }
  cancel() {
    return this.modal().close();
  }
  finish() {
    if (this.updated) this.saved.emit(this.updated);
    else this.close.emit(this.attempted);
  }
  retry() {
    clearServerIssues(this.form);
  }

  readonly submit = async () => {
    if (this.busy() || this.uncertain()) return;
    this.error.set('');
    const action = this.action();
    const actor = this.auth.user();
    if (!actor || !mayOperate(action, actor.rol_id, actor.sucursal_id, this.item())) {
      this.error.set('Tu cuenta no puede realizar esta operación.');
      return;
    }
    const body = this.payload();
    const id = this.item()?.id;
    this.busy.set(true);
    // El error cierra la confirmación para poder mostrarlo junto a su campo.
    let failure: { error: unknown } | undefined;
    try {
      const confirmed = await this.dialog.run(
        this.labels[action],
        this.review(),
        async () => {
          this.attempted = true;
          try {
            const key = await this.intent.intent('inventario', [action, id, body]);
            this.updated = await this.api.apply(action, id, body, key);
            this.intent.completed();
          } catch (error) {
            const status = (error as { status?: number } | null)?.status;
            if (
              (action === 'alta' || action === 'minimo') &&
              (status === 0 || status === undefined || status >= 500)
            )
              this.uncertain.set(true);
            failure = { error };
          }
        },
        this.labels[action],
        action === 'salidas' || action === 'ajustes' || action === 'traspasos',
      );
      if (failure) throw failure.error;
      if (!confirmed || !this.updated) return;
    } finally {
      this.busy.set(false);
    }
    this.toast.show(
      'success',
      'Inventario actualizado',
      'La operación se registró en la sucursal.',
    );
    setTimeout(() => afterNextRender(() => void this.cancel(), { injector: this.injector }));
  };
  fail(error: unknown) {
    if (this.uncertain()) this.form.disable();
    else
      this.error.set(
        applyServerIssues(this.form, locate(error), fieldNames, knownIssues(this.action())),
      );
    afterNextRender(
      () => {
        // DgForm enfoca los campos. Aquí se atiende el aviso general.
        if (document.querySelector('#inventory-form [dgControl][aria-invalid="true"]')) return;
        const notice = document.querySelector<HTMLElement>('#inventory-form .catalog-notice');
        notice?.focus({ preventScroll: true });
        notice?.scrollIntoView({ block: 'center' });
      },
      { injector: this.injector },
    );
  }
}

/** La API antepone el tipo de movimiento a la ubicación de cada error de validación. */
function locate(error: unknown) {
  if (!(error instanceof HttpErrorResponse) || !Array.isArray(error.error?.detail)) return error;
  const kinds = ['entrada', 'salida', 'ajuste', 'traspaso'];
  const detail = error.error.detail.map((issue: { loc?: unknown[] }) => ({
    ...issue,
    loc: issue.loc?.filter((part) => !kinds.includes(String(part))),
  }));
  return new HttpErrorResponse({ error: { detail }, status: error.status });
}
