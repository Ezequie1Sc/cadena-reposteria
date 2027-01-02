import {
  Component,
  Injector,
  ViewEncapsulation,
  afterNextRender,
  computed,
  inject,
  signal,
} from '@angular/core';
import { takeUntilDestroyed, toSignal } from '@angular/core/rxjs-interop';
import { debounceTime } from 'rxjs';
import { FormBuilder, ReactiveFormsModule, Validators as V } from '@angular/forms';
import { AdministrationApi } from './administration-api';
import { ReadState, WriteState } from './task-state';

import { DialogService } from '../../shared/services/dialog';
import { Skeleton } from '../../shared/components/feedback/feedback';
import { NavIcon } from '../../shared/components/icon/icon';
import { DgAlert } from '../../shared/ui/alert';
import { DgButton } from '../../shared/ui/button';
import { DgControl, DgField } from '../../shared/ui/forms/field';
import { DgForm } from '../../shared/ui/forms/form';
import { applyServerIssues, clearServerIssues } from '../../shared/ui/forms/server-issues';
import { linkIcon, mailIcon, paletteIcon, textIcon } from '../admin/catalog/icons';

const names = {
  nombre: 'el nombre comercial',
  logotipo: 'la dirección del logotipo',
  color: 'el color',
  mensaje: 'el mensaje de bienvenida',
  firma: 'la firma',
  contacto: 'el contacto',
};

@Component({
  imports: [Skeleton, ReactiveFormsModule, NavIcon, DgAlert, DgButton, DgControl, DgField, DgForm],
  templateUrl: './identity.html',
  // La biblioteca visual se carga con este módulo diferido y no pesa en el arranque.
  styleUrls: ['../../../styles/design-system.css', './admin-form.css'],
  encapsulation: ViewEncapsulation.None,
})
export class IdentityPage {
  private api = inject(AdministrationApi);
  private dialogs = inject(DialogService);
  readonly read = new ReadState<boolean>();
  readonly work = new WriteState();
  readonly form = inject(FormBuilder).nonNullable.group({
    nombre: ['', [V.required, V.maxLength(150)]],
    logotipo: ['', V.pattern(/^https?:\/\/.+/i)],
    color: ['#81533b', V.pattern(/^#[0-9a-f]{6}$/i)],
    mensaje: ['', V.maxLength(2000)],
    firma: ['', V.maxLength(300)],
    contacto: ['', V.maxLength(300)],
  });
  readonly icons = { link: linkIcon, mail: mailIcon, palette: paletteIcon, text: textIcon };
  readonly saving = signal(false);
  private readonly injector = inject(Injector);

  // Vista previa: solo usa valores con formato correcto.
  private readonly changes = toSignal(this.form.valueChanges);
  readonly view = computed(() => {
    this.changes();
    return this.form.getRawValue();
  });
  readonly tint = computed(() => {
    const { color } = this.view();
    return /^#[0-9a-f]{6}$/i.test(color) ? color : '#81533b';
  });
  /** Texto blanco o negro, el que más contraste tenga con el color elegido. */
  readonly ink = computed(() => {
    const [r, g, b] = [1, 3, 5].map((at) => {
      const level = parseInt(this.tint().slice(at, at + 2), 16) / 255;
      return level <= 0.04045 ? level / 12.92 : ((level + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.179 ? '#000000' : '#ffffff';
  });
  readonly logo = signal('');
  readonly brokenLogo = signal(false);
  constructor() {
    this.form.controls.logotipo.valueChanges
      .pipe(debounceTime(500), takeUntilDestroyed())
      .subscribe(() => {
        const { valid, value } = this.form.controls.logotipo;
        if (!valid || value === this.logo()) return;
        this.brokenLogo.set(false);
        this.logo.set(value);
      });
  }
  readonly logoIssue = () => {
    const value = this.form.controls.logotipo.value.trim();
    return /^https?:\/\/$/i.test(value)
      ? 'La dirección está incompleta. Agrega el sitio y la imagen.'
      : 'La dirección debe empezar con https://, por ejemplo https://empresa.mx/logo.png.';
  };
  pickColor(value: string) {
    this.form.controls.color.setValue(value);
    this.form.controls.color.markAsDirty();
  }

  ngOnInit() {
    void this.load();
  }
  load() {
    return this.read.load(async () => {
      const v = await this.api.identity();
      if (v) this.form.patchValue({ ...v, logotipo: v.logotipo ?? '' });
      return !!v;
    });
  }
  retry() {
    clearServerIssues(this.form);
  }
  readonly save = async () => {
    const f = this.form.getRawValue();
    this.work.error.set('');
    // El error cierra la confirmación para poder mostrarlo junto a su campo.
    let failure: { error: unknown } | undefined;
    this.saving.set(true);
    try {
      const ok = await this.dialogs.run(
        'Guardar identidad empresarial',
        'Se actualizarán los datos de presentación de la empresa.',
        async () => {
          try {
            await this.api.saveIdentity({ ...f, logotipo: f.logotipo || null });
          } catch (error) {
            failure = { error };
          }
        },
        'Guardar identidad',
      );
      if (failure) throw failure.error;
      if (!ok) return;
    } finally {
      this.saving.set(false);
    }
    this.work.success('Identidad guardada', f.nombre);
    await this.load();
  };
  fail(error: unknown) {
    this.work.error.set(applyServerIssues(this.form, error, names));
    afterNextRender(
      () => {
        // DgForm enfoca los campos. Aquí se atiende el aviso general.
        if (document.querySelector('#identity-form [dgControl][aria-invalid="true"]')) return;
        document
          .querySelector<HTMLElement>('#identity-form .form-notice')
          ?.scrollIntoView({ block: 'center' });
      },
      { injector: this.injector },
    );
  }
}
