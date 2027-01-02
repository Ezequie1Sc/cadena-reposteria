import { Nearby } from '../../administration/nearby';
import { EmptyState, Skeleton } from '../../../shared/components/feedback/feedback';
import { NavIcon } from '../../../shared/components/icon/icon';
import {
  Component,
  ComponentRef,
  DestroyRef,
  Injector,
  ViewChild,
  ViewContainerRef,
  ViewEncapsulation,
  afterNextRender,
  computed,
  effect,
  inject,
  signal,
  untracked,
  viewChild,
} from '@angular/core';
import { FormsModule, ReactiveFormsModule, FormControl, FormRecord } from '@angular/forms';
import { ProductPhoto } from '../../administration/product-photo';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { Api, errorMessage } from '../../../core/http/api';
import { AuthService } from '../../../core/auth/auth';
import { DialogService } from '../../../shared/services/dialog';
import { ToastService } from '../../../shared/services/toast.service';
import { CatalogName, CatalogRecord, Field, catalogDefinitions, labelFor } from './definitions';
import { catalogBody, fieldChecks } from './catalog-form';
import { fieldMessages, knownIssues, looks, sections } from './catalog-view';
import { DgAlert } from '../../../shared/ui/alert';
import { DgBadge } from '../../../shared/ui/badge';
import { DgButton } from '../../../shared/ui/button';
import { DgControl, DgField } from '../../../shared/ui/forms/field';
import { DgForm } from '../../../shared/ui/forms/form';
import { applyServerIssues, clearServerIssues } from '../../../shared/ui/forms/server-issues';
import type { FieldMessages } from '../../../shared/ui/forms/validation';
import { DgModal } from '../../../shared/ui/modal';
import { DgPagination } from '../../../shared/ui/pagination';
import { BRANCH_EDITOR } from './branch/branch-token';
import type { BranchEditor } from './branch/branch-editor';

interface CatalogList {
  total: number;
  items?: CatalogRecord[];
  [field: string]: unknown;
}
interface Choice {
  id: number;
  nombre: string;
  activo?: boolean;
}
const size = 20;
const money = new Intl.NumberFormat('es-MX', { style: 'currency', currency: 'MXN' });
const today = () => new Date().toLocaleDateString('sv-SE');

@Component({
  selector: 'app-admin-catalog',
  imports: [
    RouterLink,
    Nearby,
    EmptyState,
    Skeleton,
    ProductPhoto,
    NavIcon,
    FormsModule,
    ReactiveFormsModule,
    DgAlert,
    DgBadge,
    DgButton,
    DgControl,
    DgField,
    DgForm,
    DgModal,
    DgPagination,
  ],
  templateUrl: './catalog.html',
  // La biblioteca visual se carga con este módulo diferido y no pesa en el arranque.
  styleUrls: ['../../../../styles/design-system.css', './catalog.css'],
  encapsulation: ViewEncapsulation.None,
})
export class CatalogPage {
  private readonly api = inject(Api);
  private readonly router = inject(Router);
  readonly editable = computed(() =>
    this.def().fields.filter(
      (f) => !(this.name() === 'productos' && ['sku', 'imagen_url'].includes(f.key)),
    ),
  );
  setPhoto(url: string) {
    this.record.update((r) => (r ? { ...r, imagen_url: url } : r));
  }
  readonly auth = inject(AuthService);
  private readonly dialogs = inject(DialogService);
  private readonly toast = inject(ToastService);
  private readonly route = inject(ActivatedRoute);
  private readonly destroy = inject(DestroyRef);
  private readonly injector = inject(Injector);
  readonly modal = viewChild(DgModal);

  readonly name = signal<CatalogName>('productos');
  readonly def = computed(() => catalogDefinitions[this.name()]);
  readonly records = signal<CatalogRecord[]>([]);
  readonly total = signal(0);
  readonly page = signal(1);
  readonly query = signal('');
  readonly category = signal('');
  readonly active = signal(true);
  readonly paged = computed(() => ['clientes', 'productos'].includes(this.name()));
  readonly loading = signal(true);
  readonly listError = signal('');
  readonly record = signal<CatalogRecord | null>(null);
  readonly mode = signal<'new' | 'detail' | 'edit'>('detail');
  readonly shown = signal(false);
  readonly detailState = signal<'loading' | 'ready' | 'error'>('ready');
  readonly detailError = signal('');
  readonly notice = signal('');
  readonly saving = signal(false);
  @ViewChild('branchHost', { static: true, read: ViewContainerRef }) branchHost!: ViewContainerRef;
  private readonly branchForm = inject(BRANCH_EDITOR, { optional: true });
  private branchEditor?: ComponentRef<BranchEditor>;
  readonly choices = signal<Record<string, Choice[]>>({});
  form = new FormRecord<FormControl<string>>({});
  messages: Record<string, FieldMessages> = {};
  readonly today = today();
  private target?: CatalogRecord;
  private loadId = 0;
  private detailId = 0;
  private searchTimer?: ReturnType<typeof setTimeout>;
  private search = signal('');
  readonly visible = computed(() => {
    if (this.name() === 'productos') return this.records();
    if (this.paged()) {
      const query = this.query().trim().toLocaleLowerCase('es');
      return this.records().filter(
        (row) =>
          !query ||
          ['nombre', 'apellido', 'email', 'telefono'].some((key) =>
            String(row[key] ?? '')
              .toLocaleLowerCase('es')
              .includes(query),
          ),
      );
    }
    const rows = this.records().filter((row) => row.activo === this.active());
    return rows.slice((this.page() - 1) * size, this.page() * size);
  });
  readonly count = computed(() =>
    this.paged()
      ? this.total()
      : this.records().filter((row) => row.activo === this.active()).length,
  );
  readonly range = computed(() => {
    const first = (this.page() - 1) * size + 1;
    return `${first}–${Math.min(first + size - 1, this.count())} de ${this.count()}`;
  });
  readonly filtered = computed(() => !!(this.query().trim() || this.category() || !this.active()));
  readonly sections = computed(() => sections[this.name()]);
  readonly heading = computed(() =>
    this.mode() === 'new'
      ? this.def().create
      : (this.mode() === 'edit' ? 'Editar ' : 'Detalle de ') + this.def().singular,
  );
  readonly summary = computed(() => {
    const row = this.record();
    if (this.mode() === 'new') return this.def().description;
    // El detalle ya muestra el nombre junto a su estado.
    if (!row || this.mode() === 'detail') return '';
    return row['sku']
      ? `${this.nameOf(row)} · SKU ${row['sku']} (no se puede cambiar)`
      : this.nameOf(row);
  });
  readonly pages = computed(() => Math.max(1, Math.ceil(this.count() / size)));

  constructor() {
    this.route.data.pipe(takeUntilDestroyed()).subscribe((data) => {
      this.name.set(data['resource'] as CatalogName);
      clearTimeout(this.searchTimer);
      this.closeBranch();
      this.category.set('');
      this.query.set('');
      this.search.set('');
      this.page.set(1);
      this.active.set(true);
    });
    this.destroy.onDestroy(() => {
      clearTimeout(this.searchTimer);
      ++this.detailId;
      ++this.loadId;
    });
    effect(() => {
      this.api.changed();
      this.name();
      this.active();
      this.category();
      this.search();
      if (this.paged()) this.page();
      untracked(() => void this.refresh());
    });
  }

  filter(value: string) {
    this.query.set(value);
    if (this.name() === 'clientes') return;
    clearTimeout(this.searchTimer);
    this.searchTimer = setTimeout(() => {
      this.page.set(1);
      this.search.set(value.trim());
    }, 280);
  }

  async refresh() {
    const request = ++this.loadId,
      name = this.name();
    const query: Record<string, string | number | boolean> = { solo_activos: this.active() };
    // Solo clientes y usuarios interpretan false como «exclusivamente inactivos».
    if (name === 'productos' && this.category()) query['categoria_id'] = this.category();
    if (name === 'clientes') Object.assign(query, { page: this.page(), page_size: size });
    if (name === 'productos')
      Object.assign(query, { limit: size, offset: (this.page() - 1) * size });
    if (this.search() && name !== 'clientes') query['busqueda'] = this.search();
    this.loading.set(true);
    this.listError.set('');
    try {
      const sources = [...new Set(this.def().fields.flatMap((f) => (f.source ? [f.source] : [])))];
      const [data, lists] = await Promise.all([
        this.api.get<CatalogList>('/' + name, query),
        Promise.all(
          sources.map(async (source) => {
            const result = await this.api.get<Record<string, Choice[]>>(
              '/' + source,
              source === 'roles' ? {} : { solo_activos: false },
            );
            return [source, result[source]] as const;
          }),
        ),
      ]);
      if (request !== this.loadId) return;
      const rows = data[name === 'clientes' ? 'items' : name];
      if (!Array.isArray(rows))
        throw new Error('La API devolvió un formato de catálogo inesperado.');
      this.records.set(rows as CatalogRecord[]);
      this.choices.set(Object.fromEntries(lists));
      this.total.set(data.total);
      this.page.update((p) => Math.min(p, this.pages()));
    } catch (e) {
      if (request === this.loadId) {
        this.listError.set(errorMessage(e));
        this.records.set([]);
        this.total.set(0);
      }
    } finally {
      if (request === this.loadId) this.loading.set(false);
    }
  }

  label(key: string) {
    return labelFor(this.def(), key);
  }
  value(row: CatalogRecord, key: string) {
    const value = row[key];
    if (value === null || value === undefined || value === '') return '—';
    if (key === 'activo') return value ? 'Activo' : 'Inactivo';
    if (key.endsWith('_at')) return new Date(String(value)).toLocaleString('es-MX');
    if (key === 'precio') return money.format(Number(value));
    const source = this.def().fields.find((f) => f.key === key)?.source;
    if (source) return this.choices()[source]?.find((c) => c.id === value)?.nombre ?? '#' + value;
    return String(value);
  }
  nameOf(row: CatalogRecord) {
    return String(row['nombre'] ?? row['numero_empleado'] ?? '#' + row.id);
  }
  /** Campos de una sección: editables en el formulario o presentes en el registro. */
  fieldsIn(keys: string[]) {
    return keys.flatMap((key) => this.editable().filter((field) => field.key === key));
  }
  dataIn(keys: string[], row: CatalogRecord) {
    return keys.filter((key) => key in row);
  }
  look(key: string) {
    return looks[this.name()][key] ?? { noun: 'este dato' };
  }
  clearFilters() {
    clearTimeout(this.searchTimer);
    this.query.set('');
    this.search.set('');
    this.category.set('');
    this.active.set(true);
    this.page.set(1);
  }
  options(field: Field) {
    return (this.choices()[field.source!] || []).filter(
      (c) =>
        (c.activo !== false || this.record()?.[field.key] === c.id) &&
        !(field.key === 'rol_id' && c.id === 2 && this.record()?.['rol_id'] !== 2),
    );
  }
  async open(mode: 'new' | 'detail' | 'edit', row?: CatalogRecord) {
    if (this.saving()) return;
    if (mode === 'new' && this.name() === 'productos') {
      await this.router.navigateByUrl('/admin/products/new');
      return;
    }
    if (mode !== 'detail' && this.name() === 'sucursales') {
      await this.close();
      this.openBranch(row?.id ?? null);
      return;
    }
    this.mode.set(mode);
    this.target = row;
    this.shown.set(true);
    afterNextRender(() => this.modal()?.open(), { injector: this.injector });
    await this.loadRecord();
  }
  async loadRecord() {
    const request = ++this.detailId;
    const row = this.target;
    this.notice.set('');
    this.record.set(null);
    this.detailState.set('loading');
    try {
      const record = row
        ? await this.api.get<CatalogRecord>('/' + this.name() + '/' + row.id)
        : null;
      if (request !== this.detailId) return;
      this.record.set(record);
      if (this.mode() !== 'detail') this.buildForm(record);
      this.detailState.set('ready');
      if (row && this.mode() === 'edit') this.focusFirst();
    } catch (e) {
      if (request !== this.detailId) return;
      this.detailError.set(errorMessage(e));
      this.detailState.set('error');
    }
  }
  private focusFirst() {
    afterNextRender(
      () =>
        document
          .querySelector<HTMLElement>('#catalog-form [dgControl]')
          ?.focus({ preventScroll: true }),
      { injector: this.injector },
    );
  }

  private openBranch(id: number | null) {
    this.closeBranch();
    if (!this.branchForm) return;
    const editor = this.branchHost.createComponent(this.branchForm);
    editor.setInput('branchId', id);
    editor.instance.closed.subscribe(() => this.closeBranch());
    this.branchEditor = editor;
  }
  private closeBranch() {
    this.branchEditor?.destroy();
    this.branchEditor = undefined;
  }

  private buildForm(row: CatalogRecord | null) {
    this.form = new FormRecord<FormControl<string>>({});
    this.messages = {};
    for (const field of this.editable()) {
      const control = new FormControl(String(row?.[field.key] ?? ''), {
        nonNullable: true,
        validators: fieldChecks(field, !!row),
      });
      this.form.addControl(field.key, control);
      this.messages[field.key] = fieldMessages(field, this.look(field.key).noun, control);
    }
  }

  async close() {
    await this.modal()?.close();
  }
  /** El diálogo terminó de cerrarse. */
  clear() {
    ++this.detailId;
    this.shown.set(false);
    this.target = undefined;
    this.record.set(null);
    this.notice.set('');
    this.detailState.set('ready');
  }
  retry() {
    clearServerIssues(this.form);
  }

  readonly save = async () => {
    const name = this.name(),
      row = this.record(),
      body = catalogBody(this.editable(), this.form, row);
    this.notice.set('');
    if (!Object.keys(body).length) {
      this.fail(new Error('Modifica al menos un campo para guardar.'));
      return;
    }
    this.saving.set(true);
    try {
      if (row) {
        // El error cierra la confirmación para poder mostrarlo junto a su campo.
        let failure: { error: unknown } | undefined;
        const confirmed = await this.dialogs.run(
          'Guardar cambios en ' + this.nameOf(row),
          'Se actualizarán los datos de ' + this.def().singular + ' en el sistema.',
          async () => {
            try {
              await this.api.patch<CatalogRecord>('/' + name + '/' + row.id, body);
            } catch (error) {
              failure = { error };
            }
          },
          'Guardar cambios',
        );
        if (failure) throw failure.error;
        if (!confirmed) return;
      } else {
        this.form.disable();
        try {
          await this.api.post<CatalogRecord>('/' + name, body);
        } finally {
          this.form.enable();
        }
      }
    } finally {
      this.saving.set(false);
    }
    this.toast.show(
      'success',
      row ? 'Cambios guardados' : 'Registro creado',
      'El servidor confirmó la operación.',
    );
    setTimeout(() => afterNextRender(() => void this.close(), { injector: this.injector }));
  };
  fail(error: unknown) {
    const names = Object.fromEntries(this.editable().map(({ key }) => [key, this.look(key).noun]));
    this.notice.set(applyServerIssues(this.form, error, names, knownIssues));
    afterNextRender(
      () => {
        // DgForm enfoca los campos. Aquí se atiende el aviso general.
        if (document.querySelector('#catalog-form [aria-invalid="true"]')) return;
        const target = document.querySelector<HTMLElement>('#catalog-form .catalog-notice');
        target?.focus({ preventScroll: true });
        target?.scrollIntoView({ block: 'center' });
      },
      { injector: this.injector },
    );
  }

  async changeState(row: CatalogRecord) {
    const action = row.activo ? 'Desactivar' : 'Reactivar';
    const url = '/' + this.name() + '/' + row.id;
    const ok = await this.dialogs.run(
      action + ' ' + this.nameOf(row),
      row.activo ? this.def().disabledEffect : 'El registro volverá a estar activo.',
      async () => {
        if (row.activo) await this.api.remove(url);
        else await this.api.patch(url + '/reactivar', {});
      },
      action,
      row.activo,
    );
    if (ok)
      this.toast.show(
        'success',
        row.activo ? 'Registro desactivado' : 'Registro reactivado',
        this.nameOf(row),
      );
  }
}
