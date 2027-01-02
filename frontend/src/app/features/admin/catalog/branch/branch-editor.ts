import {
  Component,
  DestroyRef,
  ElementRef,
  Injector,
  ViewEncapsulation,
  afterNextRender,
  computed,
  inject,
  input,
  output,
  signal,
  viewChild,
} from '@angular/core';
import { FormControl, FormRecord, ReactiveFormsModule } from '@angular/forms';
import { Api, errorMessage } from '../../../../core/http/api';
import { Skeleton } from '../../../../shared/components/feedback/feedback';
import { NavIcon } from '../../../../shared/components/icon/icon';
import { DialogService } from '../../../../shared/services/dialog';
import { ToastService } from '../../../../shared/services/toast.service';
import { DgAlert } from '../../../../shared/ui/alert';
import { DgButton } from '../../../../shared/ui/button';
import { DgControl, DgField } from '../../../../shared/ui/forms/field';
import { DgForm } from '../../../../shared/ui/forms/form';
import { DgModal } from '../../../../shared/ui/modal';
import { catalogBody, fieldChecks } from '../catalog-form';
import { CatalogRecord, catalogDefinitions } from '../definitions';
import { applyBranchError } from './branch-errors';
import { BranchRegistry } from './branch-code';
import { BranchLocation } from './branch-location';
import type { Point } from './geocoder';
import { PhoneCountry } from './phone-country';
import { PhoneInput } from './phone-input';

// El sistema asigna el código al registrar y nadie lo edita después.
const fields = catalogDefinitions.sucursales.fields.filter((field) => field.key !== 'codigo');

@Component({
  selector: 'dg-branch-editor',
  imports: [
    ReactiveFormsModule,
    Skeleton,
    NavIcon,
    DgAlert,
    DgButton,
    DgControl,
    DgField,
    DgForm,
    DgModal,
    BranchLocation,
    PhoneCountry,
    PhoneInput,
  ],
  templateUrl: './branch-editor.html',
  // La biblioteca visual se carga con este módulo diferido y no pesa en el arranque.
  styleUrls: ['../../../../../styles/design-system.css', './branch-editor.css'],
  encapsulation: ViewEncapsulation.None,
})
export class BranchEditor {
  readonly branchId = input.required<number | null>();
  readonly closed = output<void>();
  readonly editing = computed(() => this.branchId() !== null);
  readonly modal = viewChild.required(DgModal);
  readonly alert = viewChild<ElementRef<HTMLElement>>('alert');
  readonly location = viewChild(BranchLocation);
  readonly phoneMessages = { phone: (reason: unknown) => String(reason) };
  readonly form = new FormRecord<FormControl<string>>({});
  readonly loadState = signal<'loading' | 'ready' | 'error'>('loading');
  readonly loadError = signal('');
  readonly notice = signal('');
  readonly savedPoint = signal<Point | null>(null);
  private record: CatalogRecord | null = null;
  private attempt = 0;
  private readonly api = inject(Api);
  private readonly registry = new BranchRegistry(this.api);
  private readonly dialogs = inject(DialogService);
  private readonly toast = inject(ToastService);
  private readonly injector = inject(Injector);

  constructor() {
    inject(DestroyRef).onDestroy(() => ++this.attempt);
    afterNextRender(() => this.modal().open());
  }
  ngOnInit() {
    for (const field of fields)
      this.form.addControl(
        field.key,
        new FormControl('', {
          nonNullable: true,
          // El campo de teléfono valida con el plan de numeración de cada país.
          validators: field.key === 'telefono' ? [] : fieldChecks(field, this.editing()),
        }),
      );
    if (this.editing()) void this.load();
    else this.loadState.set('ready');
  }

  async load() {
    const attempt = ++this.attempt;
    this.loadState.set('loading');
    try {
      const record = await this.api.get<CatalogRecord>('/sucursales/' + this.branchId());
      if (attempt !== this.attempt) return;
      this.record = record;
      for (const { key } of fields)
        this.form.controls[key].reset(String(record[key] ?? ''), { overwriteDefaultValue: true });
      const { latitud, longitud } = record;
      this.savedPoint.set(
        latitud != null && longitud != null
          ? { lat: Number(latitud), lng: Number(longitud) }
          : null,
      );
      this.loadState.set('ready');
    } catch (error) {
      if (attempt !== this.attempt) return;
      this.loadError.set(errorMessage(error));
      this.loadState.set('error');
    }
  }

  readonly save = async () => {
    const row = this.record;
    this.notice.set('');
    if (this.location()?.askConfirmation()) return;
    const body = catalogBody(fields, this.form, row);
    if (!Object.keys(body).length) {
      this.fail(new Error('Modifica al menos un campo para guardar.'));
      return;
    }
    if (row) {
      // El error cierra la confirmación para poder mostrarlo junto a su campo.
      let failure: { error: unknown } | undefined;
      const confirmed = await this.dialogs.run(
        'Guardar cambios en ' + row['nombre'],
        'Se actualizarán los datos de sucursal en el sistema.',
        async () => {
          try {
            await this.api.patch<CatalogRecord>('/sucursales/' + row.id, body);
          } catch (error) {
            failure = { error };
          }
        },
        'Guardar cambios',
      );
      if (failure) throw failure.error;
      if (!confirmed) return;
    } else await this.registry.create(body);
    this.toast.show(
      'success',
      row ? 'Cambios guardados' : 'Sucursal registrada',
      'El servidor confirmó la operación.',
    );
    // DgForm libera el envío al terminar esta función y entonces el modal puede cerrarse.
    setTimeout(() => afterNextRender(() => void this.modal().close(), { injector: this.injector }));
  };

  fail(error: unknown) {
    const general = applyBranchError(this.form, error);
    this.notice.set(general);
    if (!general && this.form.valid) return;
    afterNextRender(
      () => {
        // DgForm enfoca los campos. Aquí se atienden el aviso general y la ubicación sin campo visible.
        const invalid = document.querySelector('#branch-form [dgControl][aria-invalid="true"]');
        if (invalid) return;
        const target =
          this.alert()?.nativeElement ??
          document.querySelector<HTMLElement>('#branch-form [data-location-error]');
        target?.focus({ preventScroll: true });
        target?.scrollIntoView({ block: 'center' });
      },
      { injector: this.injector },
    );
  }
}
