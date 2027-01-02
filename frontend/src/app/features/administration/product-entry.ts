import { rememberPhoto } from './photo-receipt';
import {
  Component,
  Injector,
  ViewEncapsulation,
  afterNextRender,
  inject,
  signal,
} from '@angular/core';
import { FormBuilder, ReactiveFormsModule, Validators as V } from '@angular/forms';
import { RouterLink } from '@angular/router';
import { AdministrationApi, Created, Photo, ProductInput } from './administration-api';
import { PhotoInput } from './photo-input';
import { ReadState, WriteState, digest } from './task-state';
import { Skeleton } from '../../shared/components/feedback/feedback';
import { NavIcon } from '../../shared/components/icon/icon';
import { DgAlert } from '../../shared/ui/alert';
import { DgButton } from '../../shared/ui/button';
import { DgControl, DgField } from '../../shared/ui/forms/field';
import { DgForm } from '../../shared/ui/forms/form';
import { applyServerIssues, clearServerIssues } from '../../shared/ui/forms/server-issues';
import { priceIssue } from '../admin/catalog/catalog-view';
import { imageIcon, textIcon } from '../admin/catalog/icons';

const names = {
  nombre: 'el nombre',
  precio: 'el precio',
  categoria_id: 'la categoría',
  descripcion: 'la descripción',
  sucursal_id: 'la sucursal',
  existencias_iniciales: 'las existencias iniciales',
  stock_minimo: 'el stock mínimo',
};
const known = {
  'Categoría no disponible': {
    field: 'categoria_id',
    text: 'Esta categoría ya no está disponible. Selecciona otra.',
  },
  'Sucursal no disponible': {
    text: 'Una de las sucursales ya no está disponible. Quítala o selecciona otra.',
  },
};
@Component({
  imports: [
    ReactiveFormsModule,
    RouterLink,
    PhotoInput,
    Skeleton,
    NavIcon,
    DgAlert,
    DgButton,
    DgControl,
    DgField,
    DgForm,
  ],
  templateUrl: './product-entry.html',
  // La biblioteca visual se carga con este módulo diferido y no pesa en el arranque.
  styleUrls: ['../../../styles/design-system.css', './admin-form.css'],
  encapsulation: ViewEncapsulation.None,
})
export class ProductEntry {
  private api = inject(AdministrationApi);
  private fb = inject(FormBuilder).nonNullable;
  readonly options = new ReadState<Awaited<ReturnType<ProductEntry['choices']>>>();
  readonly write = new WriteState();
  readonly progress = signal<number | null>(null);
  file: File | null = null;
  readonly invalidPhoto = signal(false);
  readonly imageIcon = imageIcon;
  readonly textIcon = textIcon;
  private readonly injector = inject(Injector);
  readonly messages = {
    nombre: { required: 'Ingresa el nombre del producto.' },
    categoria_id: { min: 'Selecciona una categoría.' },
    sucursal_id: { min: 'Selecciona una sucursal.' },
    precio: {
      required: 'Ingresa el precio.',
      pattern: () => priceIssue(this.form.controls.precio.value),
    },
    cantidad: {
      required: 'Escribe un número entero. Usa 0 si no hay.',
      min: 'La cantidad no puede ser negativa.',
      max: 'La cantidad supera el máximo permitido.',
      pattern: 'Usa un número entero, sin decimales.',
    },
  };
  readonly form = this.fb.group({
    nombre: ['', [V.required, V.minLength(2), V.maxLength(150)]],
    precio: ['', [V.required, V.pattern(/^\d{1,10}(\.\d{1,2})?$/)]],
    categoria_id: [0, V.min(1)],
    descripcion: ['', V.maxLength(4000)],
    inventarios: this.fb.array([this.stock()]),
  });
  stock() {
    const qty = [V.required, V.min(0), V.max(2147483647), V.pattern(/^\d+$/)];
    return this.fb.group({
      sucursal_id: [0, V.min(1)],
      existencias_iniciales: [0, qty],
      stock_minimo: [0, qty],
    });
  }
  choices() {
    return Promise.all([this.api.categories(), this.api.branches()] as const);
  }
  load() {
    return this.options.load(() => this.choices());
  }
  ngOnInit() {
    void this.load();
  }
  readonly created = signal<Created | null>(null);
  /** Una sucursal solo puede elegirse en una fila. */
  taken(branch: number, row: number) {
    return this.form.controls.inventarios.controls.some(
      (group, index) => index !== row && group.controls.sucursal_id.value === branch,
    );
  }
  retry() {
    clearServerIssues(this.form);
  }
  readonly save = async () => {
    if (this.invalidPhoto()) return;
    const v = this.form.getRawValue();
    const repeated = v.inventarios.findIndex((item, index) =>
      v.inventarios.slice(0, index).some((other) => other.sucursal_id === item.sucursal_id),
    );
    if (repeated >= 0) {
      this.form.controls.inventarios.at(repeated).controls.sucursal_id.setErrors({
        server: 'Selecciona una sucursal diferente en cada fila.',
      });
      return;
    }
    const body = { ...v, nombre: v.nombre.trim(), descripcion: v.descripcion.trim() || null };
    let failure: { error: unknown } | undefined;
    this.form.disable();
    await this.write.run(async () => {
      try {
        await this.send(body);
      } catch (error) {
        failure = { error };
        throw error;
      }
    });
    this.form.enable();
    if (!failure) return;
    this.write.error.set(applyServerIssues(this.form, failure.error, names, known));
    afterNextRender(
      () => {
        // DgForm enfoca los campos. Aquí se atiende el aviso general.
        if (document.querySelector('#product-form [dgControl][aria-invalid="true"]')) return;
        const notice = document.querySelector<HTMLElement>('#product-form .form-notice');
        notice?.focus({ preventScroll: true });
        notice?.scrollIntoView({ block: 'center' });
      },
      { injector: this.injector },
    );
  };
  private async send(body: ProductInput) {
    const key = await this.write.intent('producto', [
      body,
      this.file ? await digest(await this.file.arrayBuffer()) : null,
    ]);
    this.progress.set(null);
    const r = this.file
      ? await this.api.upload<Created & Photo>(
          '/administracion/productos/con-imagen',
          this.file,
          key,
          (n) => this.progress.set(n),
          body,
        )
      : await this.api.createProduct(body, key);
    if ('imagen_id' in r) rememberPhoto(r as Created & Photo);
    this.created.set(r);
    this.write.success('Producto creado', r.producto.nombre + ' · ' + r.producto.sku);
  }
}
