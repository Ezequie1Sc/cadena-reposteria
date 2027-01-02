import {
  ChangeDetectionStrategy,
  Component,
  DestroyRef,
  ViewEncapsulation,
  computed,
  effect,
  inject,
  signal,
  untracked,
} from '@angular/core';
import { FormsModule } from '@angular/forms';
import { RouterLink } from '@angular/router';
import { posIcons } from '../../../../shared/components/icon/pos-icons';
import { EmptyState, Skeleton } from '../../../../shared/components/feedback/feedback';
import { NavIcon } from '../../../../shared/components/icon/icon';
import { DgAlert } from '../../../../shared/ui/alert';
import { DgButton } from '../../../../shared/ui/button';
import { DgControl, DgField } from '../../../../shared/ui/forms/field';
import { DgForm } from '../../../../shared/ui/forms/form';
import { DgPagination } from '../../../../shared/ui/pagination';
import { DataTable } from '../../../../shared/components/data-table/data-table';
import { HorizontalBarChart, type BarDatum } from '../../../../shared/charts/bar-chart';
import { DonutChart, type DonutSlice } from '../../../../shared/charts/donut-chart';
import { Api, errorMessage } from '../../../../core/http/api';
import {
  CatalogEntry,
  ReportName,
  cents,
  readable,
  columnTitles,
  currentDay,
  formatMoney,
  reportColumns,
  reportTitles,
  shiftDay,
  startOfDay,
  zone,
} from '../report-models';

type Cell = string | number | null;
type ReportRow = Record<string, Cell>;
interface Filter {
  name: ReportName;
  branch: string;
  from: string;
  to: string;
  group: string;
  order: string;
  least: boolean;
  paid: boolean;
  low: boolean;
  movement: string;
}
const pageSize = 25;
const initial = (): Filter => ({
  name: 'ventas',
  branch: '',
  from: shiftDay(currentDay(), -29),
  to: currentDay(),
  group: 'dia',
  order: 'grupo',
  least: false,
  paid: true,
  low: false,
  movement: '',
});

@Component({
  selector: 'app-admin-reports',
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [
    EmptyState,
    Skeleton,
    NavIcon,
    DgAlert,
    DgButton,
    DgControl,
    DgField,
    DgForm,
    DgPagination,
    DataTable,
    HorizontalBarChart,
    DonutChart,
    FormsModule,
    RouterLink,
  ],
  templateUrl: './reports.html',
  styleUrls: [
    '../../../../../styles/design-system.css',
    '../../catalog/catalog.css',
    '../../../commerce/commerce.css',
    './reports.css',
  ],
  encapsulation: ViewEncapsulation.None,
})
export class ReportsPage {
  private readonly api = inject(Api);
  readonly zone = zone;
  readonly titles = reportTitles;
  readonly types = Object.keys(reportTitles) as ReportName[];
  readonly columns = reportColumns;
  readonly labels = columnTitles;
  readonly downloadIcon = posIcons.download;
  readonly icons: Record<ReportName, string> = {
    canales: 'store',
    ventas: 'sales',
    productos: 'cake',
    pagos: 'payment',
    inventarios: 'stock',
    movimientos: 'orders',
  };
  readonly ranges = [
    { label: 'Hoy', days: 1 },
    { label: '7 días', days: 7 },
    { label: '30 días', days: 30 },
    { label: '90 días', days: 90 },
  ];
  readonly send = () => this.apply();
  setRange(days: number) {
    this.draft.to = currentDay();
    this.draft.from = shiftDay(this.draft.to, 1 - days);
  }
  isRange(days: number) {
    return this.draft.to === currentDay() && this.draft.from === shiftDay(this.draft.to, 1 - days);
  }
  /** Presentación legible de los códigos. La exportación conserva los valores originales. */
  readonly shown = computed(() => {
    const keys = this.columns[this.applied().name];
    return this.cells().map((row) =>
      row.map((cell, i) =>
        ['canal', 'metodo', 'estado', 'tipo', 'referencia_tipo'].includes(keys[i])
          ? readable(cell)
          : cell,
      ),
    );
  });
  readonly numeric = computed(() =>
    this.columns[this.applied().name].flatMap((key, i) =>
      [
        'productos',
        'envios',
        'devoluciones',
        'neto',
        'ventas',
        'total',
        'cantidad',
        'pagos',
        'stock_minimo',
      ].includes(key)
        ? [i]
        : [],
    ),
  );
  draft = initial();
  readonly applied = signal<Filter>(this.draft);
  readonly rows = signal<ReportRow[]>([]);
  readonly branches = signal<CatalogEntry[]>([]);
  readonly products = signal<Record<number, string>>({});
  readonly page = signal(1);
  readonly hasNext = signal(false);
  readonly loading = signal(true);
  readonly error = signal('');
  readonly formError = signal('');

  readonly periodTotal = computed(() => {
    const total = this.rows()[0]?.['total_periodo'];
    return total == null ? null : formatMoney(total);
  });

  readonly headers = computed(() =>
    this.columns[this.applied().name].map((key) => this.labels[key]),
  );

  readonly cells = computed(() =>
    this.rows().map((row) =>
      this.columns[this.applied().name].map((key) => this.format(key, row[key])),
    ),
  );

  readonly barItems = computed<readonly BarDatum[]>(() => {
    const filter = this.applied();
    if (filter.name !== 'ventas' && filter.name !== 'productos') return [];
    const key = filter.name === 'ventas' ? 'grupo' : 'producto_id';
    return this.rows()
      .slice(0, 8)
      .map((row) => {
        const value = Number(row[filter.name === 'productos' ? 'cantidad' : 'total']) || 0;
        const badge =
          filter.name === 'productos' && row['cantidad'] != null
            ? `${row['cantidad']} uds`
            : row['ventas'] != null
              ? `${row['ventas']} ops`
              : undefined;
        return {
          label: this.format(key, row[key]),
          value,
          formattedValue: formatMoney(row['total'] ?? 0),
          badge,
        };
      });
  });

  readonly donutSlices = computed<readonly DonutSlice[]>(() => {
    const filter = this.applied();
    if (filter.name !== 'canales' && !(filter.name === 'pagos' && filter.paid)) return [];
    const labelKey = filter.name === 'canales' ? 'canal' : 'metodo';
    const valueKey = filter.name === 'canales' ? 'neto' : 'total';
    const buckets = new Map<string, number>();
    for (const row of this.rows()) {
      const label = readable(this.format(labelKey, row[labelKey] ?? row['estado'] ?? 'Otro'));
      const val = cents(row[valueKey] ?? 0) || 0;
      if (val > 0) buckets.set(label, (buckets.get(label) ?? 0) + val);
    }
    return Array.from(buckets.entries())
      .map(([label, value]) => ({ label, value: value / 100, formatted: formatMoney(value / 100) }));
  });

  readonly donutTotalFormatted = computed(() =>
    formatMoney(this.donutSlices().reduce((sum, s) => sum + Math.round(s.value * 100), 0) / 100),
  );

  private seq = 0;

  constructor() {
    inject(DestroyRef).onDestroy(() => ++this.seq);
    effect(() => {
      const filter = this.applied();
      const page = this.page();
      this.api.changed();
      untracked(() => void this.load(filter, page));
    });
  }

  exportPage() {
    const quote = (value: string) => {
      const safe = /^[=+@\-\t\r]/.test(value) ? "'" + value : value;
      return '"' + safe.replaceAll('"', '""') + '"';
    };
    const csv = [this.headers(), ...this.cells()]
      .map((row) => row.map((cell) => quote(String(cell))).join(','))
      .join('\r\n');
    const url = URL.createObjectURL(new Blob(['\uFEFF', csv], { type: 'text/csv;charset=utf-8' }));
    const link = document.createElement('a');
    link.href = url;
    link.download = this.applied().name + '-pagina-' + this.page() + '.csv';
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  select(name: ReportName) {
    this.draft = { ...this.applied(), name };
    this.apply();
  }

  get selectedMonth() {
    const from = this.draft.from;
    return from?.endsWith('-01') && this.draft.to && shiftDay(this.draft.to, 1) === this.nextMonth(from)
      ? from.slice(0, 7) : '';
  }

  private nextMonth(first: string) {
    const next = new Date(first + 'T12:00:00Z');
    next.setUTCMonth(next.getUTCMonth() + 1);
    return next.toISOString().slice(0, 10);
  }

  setMonth(month: string) {
    if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(month)) return;
    this.draft.from = month + '-01';
    this.draft.to = shiftDay(this.nextMonth(this.draft.from), -1);
  }

  apply() {
    this.formError.set('');
    if (
      this.draft.name !== 'inventarios' &&
      this.draft.from &&
      this.draft.to &&
      this.draft.from > this.draft.to
    ) {
      this.formError.set('La fecha final debe ser igual o posterior a la inicial.');
      return;
    }
    this.page.set(1);
    this.applied.set({ ...this.draft });
  }

  async load(filter: Filter = this.applied(), page: number = this.page()) {
    const id = ++this.seq;
    this.error.set('');
    this.loading.set(true);
    const params: Record<string, string | number | boolean | undefined> = {
      sucursal_id: filter.branch || undefined,
      limit: pageSize + 1,
      offset: (page - 1) * pageSize,
    };
    if (filter.name !== 'inventarios') {
      if (filter.from) params['desde'] = startOfDay(filter.from);
      if (filter.to) params['hasta'] = startOfDay(shiftDay(filter.to, 1));
    }
    switch (filter.name) {
      case 'ventas':
        Object.assign(params, {
          agrupacion: filter.group,
          orden: filter.order,
          zona_horaria: zone,
        });
        break;
      case 'productos':
        params['menos_vendidos'] = filter.least;
        break;
      case 'pagos':
        params['solo_confirmados'] = filter.paid;
        break;
      case 'inventarios':
        params['solo_bajo_stock'] = filter.low;
        break;
      case 'movimientos':
        params['tipo'] = filter.movement || undefined;
        break;
    }
    try {
      const [rows, branches, products] = await Promise.all([
        filter.name === 'canales'
          ? this.api
              .get<Record<string, ReportRow>>('/reportes/canales', {
                sucursal_id: params['sucursal_id'],
                desde: params['desde'],
                hasta: params['hasta'],
              })
              .then((result) => Object.entries(result).map(([canal, data]) => ({ canal, ...data })))
          : this.api.get<ReportRow[]>('/reportes/' + filter.name, params),
        this.api.get<{ sucursales: CatalogEntry[] }>('/sucursales', { solo_activos: false }),
        ['productos', 'inventarios'].includes(filter.name)
          ? this.api.get<{ productos: CatalogEntry[] }>('/productos', { solo_activos: false })
          : Promise.resolve({ productos: [] as CatalogEntry[] }),
      ]);
      if (id !== this.seq) return;
      this.rows.set(rows.slice(0, pageSize));
      this.hasNext.set(rows.length > pageSize);
      this.branches.set(branches.sucursales);
      this.products.set(Object.fromEntries(products.productos.map((p) => [p.id, p.nombre])));
    } catch (e) {
      if (id === this.seq) {
        this.error.set(errorMessage(e));
        this.rows.set([]);
        this.hasNext.set(false);
      }
    } finally {
      if (id === this.seq) this.loading.set(false);
    }
  }

  format(key: string, value: Cell) {
    if (value === null || value === undefined) return '—';
    if (['total', 'productos', 'envios', 'devoluciones', 'neto'].includes(key))
      return formatMoney(value);
    if (key === 'producto_id') return this.products()[Number(value)] ?? 'Producto #' + value;
    if (key === 'sucursal_id' || (key === 'grupo' && this.applied().group === 'sucursal'))
      return this.branches().find((b) => b.id === Number(value))?.nombre ?? 'Sucursal #' + value;
    if (key === 'grupo' && this.applied().group === 'empleado')
      return value === 'EN_LINEA' ? 'En línea' : 'Empleado #' + value;
    if (key === 'grupo' && this.applied().name === 'ventas') {
      const day = String(value).split(' ')[0];
      if (this.applied().group === 'mes') return day.slice(0, 7);
      if (this.applied().group === 'anio') return day.slice(0, 4);
      if (this.applied().group === 'semana') return 'Semana del ' + day;
      return day;
    }
    if (key === 'created_at' || key === 'updated_at')
      return new Date(value).toLocaleString('es-MX', { timeZone: zone });
    return String(value);
  }
}
