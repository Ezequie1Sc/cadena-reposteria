import { Component, inject, signal, DestroyRef } from '@angular/core';
import { bootstrapApplication } from '@angular/platform-browser';
import {
  ReactiveFormsModule,
  FormsModule,
  FormBuilder,
  FormControl,
  Validators,
} from '@angular/forms';
import { timer, map } from 'rxjs';
import {
  applyThemeToDocument,
  THEME_OPTIONS,
  ThemeId,
} from '../../src/app/core/theme/theme.service';
import { DgAlert } from '../../src/app/shared/ui/alert';
import { NavIcon } from '../../src/app/shared/components/icon/icon';
import { Skeleton, EmptyState } from '../../src/app/shared/components/feedback/feedback';
import { DgField, DgControl } from '../../src/app/shared/ui/forms/field';
import { DgFile } from '../../src/app/shared/ui/forms/file';
import { DgForm } from '../../src/app/shared/ui/forms/form';
import { applyFieldIssues } from '../../src/app/shared/ui/forms/validation';
import { DgButton } from '../../src/app/shared/ui/button';
import { DgModal, DialogSize, dialogWidths } from '../../src/app/shared/ui/modal';

const wait = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms));
@Component({
  selector: 'dg-showcase',
  imports: [
    ReactiveFormsModule,
    FormsModule,
    NavIcon,
    DgAlert,
    DgField,
    DgControl,
    DgForm,
    DgFile,
    DgButton,
    DgModal,
    Skeleton,
    EmptyState,
  ],
  templateUrl: './demo.html',
  styleUrl: './demo.css',
})
class Showcase {
  readonly themes = THEME_OPTIONS;
  readonly theme = signal<ThemeId>('cocoa');
  readonly menu = [
    [
      'Formulario',
      'invoice',
      'Campos y selección',
      'Prueba los controles en una ficha de producto. Los cambios solo viven en esta página.',
    ],
    [
      'Validaciones',
      'success',
      'Estados de campo',
      'Edita los valores para ver cómo cambian los mensajes y los indicadores.',
    ],
    [
      'Archivos',
      'stock',
      'Imágenes y archivos',
      'Selecciona archivos locales para probar el selector y la vista previa.',
    ],
    [
      'Modales',
      'dashboard',
      'Modales y acciones',
      'Compara los cinco tamaños, la navegación por teclado y las acciones en curso.',
    ],
    [
      'Carga',
      'chart',
      'Carga y resultados',
      'Observa la onda sincronizada y cambia el resultado de la consulta.',
    ],
    [
      'Mensajes',
      'info',
      'Mensajes y avisos',
      'Compara la jerarquía de los avisos, las confirmaciones y los estados vacíos.',
    ],
  ] as const;
  readonly tab = signal(0);
  selectTab(i: number) {
    this.tab.set(i);
    if (i === 4) this.replay();
  }
  chooseTheme(id: ThemeId) {
    this.theme.set(id);
    applyThemeToDocument(id);
  }
  private readonly fb = inject(FormBuilder).nonNullable;
  readonly product = this.fb.group({
    name: ['', [Validators.required, Validators.minLength(3)]],
    category: ['', Validators.required],
    price: new FormControl<number | null>(null, [Validators.required, Validators.min(0)]),
    stock: new FormControl<number | null>(null, [Validators.min(0), Validators.pattern(/^\d+$/)]),
    date: '',
    time: '',
    notes: ['', Validators.maxLength(160)],
    shop: true,
    delivery: false,
    active: true,
    notify: false,
  });
  readonly saved = signal(false);
  readonly general = signal('');
  readonly server = signal(false);
  readonly submitProduct = async () => {
    this.saved.set(false);
    this.general.set('');
    const snapshot = this.product.getRawValue();
    await wait(950);
    if (JSON.stringify(snapshot) !== JSON.stringify(this.product.getRawValue())) return;
    if (this.server()) {
      this.general.set(
        applyFieldIssues(this.product, [{ loc: ['body', 'name'], type: 'duplicate' }], {
          name: { duplicate: 'Este nombre ya está registrado. Elige uno diferente.' },
        }),
      );
      this.server.set(false);
      return;
    }
    this.saved.set(true);
  };
  resetProduct() {
    this.product.reset();
    this.saved.set(false);
    this.server.set(false);
    this.general.set('');
  }
  readonly examples = this.fb.group({
    neutral: '',
    valid: ['maria@example.mx', Validators.email],
    invalid: ['maria@', Validators.email],
    disabled: { value: 'No disponible', disabled: true },
    read: 'DG-2026',
    password: ['', Validators.minLength(8)],
    pending: ['', [Validators.required], [() => timer(1800).pipe(map(() => null))]],
  });
  readonly image = new FormControl<File | null>(null, (control) => {
    const value = control.value as File | null;
    return value && !['image/png', 'image/webp', 'image/jpeg'].includes(value.type)
      ? { format: true }
      : null;
  });
  readonly files = new FormControl<File[]>([], { nonNullable: true });
  readonly sizes = Object.keys(dialogWidths) as DialogSize[];
  readonly widths = dialogWidths;
  readonly size = signal<DialogSize>('lg');
  readonly modalBusy = signal(false);
  readonly modalResult = signal('');
  readonly demoFields = [
    'Nombre',
    'Apellido',
    'Correo electrónico',
    'Teléfono',
    'Puesto',
    'Departamento',
    'Turno',
    'Referencia',
  ];
  readonly modalSaved = signal(false);
  readonly sample = this.fb.group({
    ...Object.fromEntries(this.demoFields.slice(1).map((label) => [label, ''])),
    name: ['', Validators.required],
  });
  readonly submitModal = async () => {
    await wait(850);
    this.modalSaved.set(true);
  };
  async confirm(modal: DgModal) {
    if (this.modalBusy()) return;
    this.modalBusy.set(true);
    await wait(850);
    this.modalBusy.set(false);
    this.modalResult.set('Se confirmó la acción de prueba.');
    await modal.close();
  }
  readonly outcomes = ['Cargando', 'Contenido', 'Vacío', 'Error'] as const;
  readonly load = signal<'loading' | 'ready' | 'empty' | 'error'>('loading');
  readonly shapes = [
    'form',
    'table',
    'cards',
    'detail',
    'image',
    'select',
    'map',
    'chart',
    'filter',
    'dashboard',
  ] as const;
  readonly names = [
    'Formulario',
    'Tabla',
    'Tarjetas',
    'Detalle',
    'Imagen',
    'Selector',
    'Mapa · solo marcador de carga',
    'Gráfica',
    'Filtro',
    'Resumen',
  ];
  readonly slow = signal(false);
  readonly replayId = signal(0);
  private elapsed?: ReturnType<typeof setTimeout>;
  replay(slow = false) {
    this.slow.set(slow);
    clearTimeout(this.elapsed);
    this.replayId.update((id) => id + 1);
    this.load.set('loading');
    if (!slow) this.elapsed = setTimeout(() => this.load.set('ready'), 8000);
  }
  result(i: number) {
    if (!i) {
      this.replay();
      return;
    }
    this.slow.set(false);
    clearTimeout(this.elapsed);
    this.load.set((['loading', 'ready', 'empty', 'error'] as const)[i]);
  }
  constructor() {
    this.examples.controls.valid.markAsTouched();
    this.examples.controls.invalid.markAsTouched();
    inject(DestroyRef).onDestroy(() => clearTimeout(this.elapsed));
  }
}
void bootstrapApplication(Showcase);
