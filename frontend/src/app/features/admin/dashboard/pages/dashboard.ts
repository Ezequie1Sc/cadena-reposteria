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
import { Entry } from '../../../commerce/models';
import { NavIcon } from '../../../../shared/components/icon/icon';
import { EmptyState, Skeleton } from '../../../../shared/components/feedback/feedback';
import { DgBadge } from '../../../../shared/ui/badge';
import { DgControl, DgField } from '../../../../shared/ui/forms/field';
import { AnimatedNumber } from '../../../../shared/charts/animated-number';
import { SparklineChart } from '../../../../shared/charts/sparkline';
import { AreaLineChart, type AreaPoint } from '../../../../shared/charts/area-line-chart';
import { HorizontalBarChart, type BarDatum } from '../../../../shared/charts/bar-chart';
import { DonutChart, type DonutSlice } from '../../../../shared/charts/donut-chart';
import { Api, errorMessage } from '../../../../core/http/api';
import { AuthService } from '../../../../core/auth/auth';
import {
  CatalogEntry,
  cents,
  DashboardData,
  SalesGroup,
  currentDay,
  formatMoney,
  readable,
  shiftDay,
  startOfDay,
  zone,
} from '../../reports/report-models';

@Component({
  selector: 'app-admin-dashboard',
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [
    NavIcon,
    EmptyState,
    Skeleton,
    DgBadge,
    DgControl,
    DgField,
    AnimatedNumber,
    SparklineChart,
    AreaLineChart,
    HorizontalBarChart,
    DonutChart,
    FormsModule,
    RouterLink,
  ],
  templateUrl: './dashboard.html',
  styleUrls: [
    '../../../../../styles/design-system.css',
    '../../catalog/catalog.css',
    './dashboard.css',
  ],
  encapsulation: ViewEncapsulation.None,
})
export class DashboardPage {
  readonly auth = inject(AuthService);
  private readonly api = inject(Api);
  readonly employeeTotal = signal<number | null>(null);
  readonly summary = signal<DashboardData | null>(null);
  readonly recent = signal<Entry[]>([]);
  readonly recentError = signal('');
  readonly previousTotal = signal<number | null>(null);
  readonly channels = signal<Record<string, { neto: string }>>({});
  readonly sales = signal<SalesGroup[]>([]);
  readonly productNames = signal<Record<number, string>>({});
  readonly branches = signal<CatalogEntry[]>([]);
  readonly branch = signal('');
  readonly days = signal(7);
  readonly chartBusy = signal(true);
  readonly chartError = signal('');
  readonly chartRetry = signal(0);
  readonly branchBusy = signal(true);
  readonly branchError = signal('');
  private chartId = 0;
  readonly loading = signal(true);
  readonly error = signal('');
  readonly retry = signal(0);
  readonly money = formatMoney;
  readonly readable = readable;
  readonly recentBusy = signal(true);
  readonly periodOptions = [7, 30, 90] as const;

  readonly dateText = new Intl.DateTimeFormat('es-MX', {
    dateStyle: 'long',
    timeZone: zone,
  }).format(new Date());

  private sequence = 0;

  readonly series = computed(() => {
    const rows = this.sales();
    const count = this.days();
    const today = currentDay();
    const map = new Map(rows.map((r) => [r.grupo.slice(0, 10), r]));
    return Array.from({ length: count }, (_, i) => {
      const date = shiftDay(today, i + 1 - count);
      const data = map.get(date);
      return { date, ventas: data?.ventas ?? 0, total: data?.total ?? '0' };
    });
  });

  readonly areaPoints = computed<readonly AreaPoint[]>(() =>
    this.series().map((row) => ({
      label: this.label(row.date),
      shortLabel: this.label(row.date),
      value: Number(row.total) || 0,
      secondary: `${row.ventas} ${row.ventas === 1 ? 'venta' : 'ventas'}`,
    })),
  );

  readonly revenueSpark = computed(() => this.series().map((row) => Number(row.total) || 0));
  readonly countSpark = computed(() => this.series().map((row) => row.ventas));

  readonly periodCount = computed(() => this.sales().reduce((n, r) => n + r.ventas, 0));
  readonly periodSales = computed(() => Number(this.sales()[0]?.total_periodo ?? 0));
  readonly averageTicket = computed(() => {
    const count = this.periodCount();
    return count > 0 ? this.periodSales() / count : 0;
  });

  readonly periodDeltaPct = computed<number | null>(() => {
    const prev = this.previousTotal();
    if (prev === null || prev <= 0) return null;
    return Math.round(((this.periodSales() - prev) / prev) * 1000) / 10;
  });

  readonly topProductsBars = computed<readonly BarDatum[]>(() => {
    const s = this.summary();
    if (!s) return [];
    const names = this.productNames();
    return s.productos_mas_vendidos.map((p) => ({
      label: names[p.producto_id] || 'Producto #' + p.producto_id,
      value: p.cantidad,
      formattedValue: formatMoney(p.total),
      badge: `${p.cantidad} ${p.cantidad === 1 ? 'ud' : 'uds'}`,
    }));
  });

  readonly channelSlices = computed<readonly DonutSlice[]>(() => {
    return Object.entries(this.channels())
      .filter(([, row]) => Number(row.neto) > 0)
      .map(([label, row]) => ({
        label: readable(label),
        value: Number(row.neto),
        formatted: formatMoney(row.neto),
      }));
  });

  readonly channelTotalFormatted = computed(() =>
    formatMoney(Object.values(this.channels()).reduce((sum, row) => sum + cents(row.neto), 0) / 100),
  );

  readonly firstDay = computed(() => this.label(this.series()[0].date));
  readonly lastDay = computed(() => this.label(this.series().at(-1)!.date));

  constructor() {
    inject(DestroyRef).onDestroy(() => {
      ++this.sequence;
      ++this.chartId;
    });
    effect(() => {
      this.chartRetry();
      this.api.changed();
      const branch = this.branch();
      const days = this.days();
      untracked(() => void this.loadSales(branch, days));
    });
    effect(() => {
      this.retry();
      this.api.changed();
      const branch = this.branch();
      untracked(() => void this.load(branch));
    });
  }

  branchName(id?: number | null): string {
    return this.branches().find((b) => b.id === id)?.nombre ?? (id ? '#' + id : '—');
  }
  numeric(value: string | number | null | undefined): number {
    return Number(value) || 0;
  }

  saleTone(status?: string): 'positive' | 'warning' | 'negative' | 'neutral' {
    if (!status) return 'neutral';
    if (['COMPLETADA', 'PAGADA', 'ENTREGADA', 'CONFIRMADA'].includes(status)) return 'positive';
    if (['CANCELADA', 'VENCIDA', 'DEVUELTA'].includes(status)) return 'negative';
    if (['PENDIENTE', 'EN_PROCESO'].includes(status)) return 'warning';
    return 'neutral';
  }

  label(day: string): string {
    return new Intl.DateTimeFormat('es-MX', {
      day: 'numeric',
      month: 'short',
      timeZone: 'UTC',
    }).format(new Date(day + 'T12:00:00Z'));
  }

  private async loadSales(branch: string, days: number) {
    const id = ++this.chartId;
    const today = currentDay();
    this.channels.set({});
    this.chartBusy.set(true);
    this.chartError.set('');
    try {
      const common = {
        sucursal_id: branch || undefined,
        zona_horaria: zone,
        orden: 'grupo',
        limit: 100,
      };
      const from = shiftDay(today, 1 - days);
      const [channels, rows, prior] = await Promise.all([
        this.api
          .get<Record<string, { neto: string }>>('/reportes/canales', {
            sucursal_id: branch || undefined,
            desde: startOfDay(from),
            hasta: startOfDay(shiftDay(today, 1)),
          })
          .catch(() => ({})),
        this.api.get<SalesGroup[]>('/reportes/ventas', {
          ...common,
          desde: startOfDay(from),
          hasta: startOfDay(shiftDay(today, 1)),
          agrupacion: 'dia',
        }),
        this.api
          .get<SalesGroup[]>('/reportes/ventas', {
            ...common,
            desde: startOfDay(shiftDay(from, -days)),
            hasta: startOfDay(from),
            agrupacion: 'mes',
          })
          .then((result) => Number(result[0]?.total_periodo ?? 0))
          .catch(() => null),
      ]);
      if (id === this.chartId) {
        this.channels.set(channels);
        this.sales.set(rows);
        this.previousTotal.set(prior);
      }
    } catch (e) {
      if (id === this.chartId) this.chartError.set(errorMessage(e));
    } finally {
      if (id === this.chartId) this.chartBusy.set(false);
    }
  }

  private async load(branch: string) {
    const id = ++this.sequence;
    this.loading.set(true);
    this.error.set('');
    this.branchBusy.set(true);
    this.employeeTotal.set(null);
    void this.api
      .get<{ total: number }>('/empleados', {
        limit: 1,
        estado: 'ACTIVO',
        sucursal_id: branch || undefined,
      })
      .then((r) => {
        if (id === this.sequence) this.employeeTotal.set(r.total);
      })
      .catch(() => {});
    this.branchError.set('');
    void this.api
      .get<{ sucursales: CatalogEntry[] }>('/sucursales', { solo_activos: false })
      .then((r) => {
        if (id === this.sequence) this.branches.set(r.sucursales);
      })
      .catch((e) => {
        if (id === this.sequence) this.branchError.set(errorMessage(e));
      })
      .finally(() => {
        if (id === this.sequence) this.branchBusy.set(false);
      });
    this.recent.set([]);
    this.recentError.set('');
    this.recentBusy.set(true);
    void this.api
      .get<{ ventas: Entry[] }>('/ventas', { limit: 5, sucursal_id: branch || undefined })
      .then((r) => {
        if (id === this.sequence) this.recent.set(r.ventas);
      })
      .catch((e) => {
        if (id === this.sequence) this.recentError.set(errorMessage(e));
      })
      .finally(() => {
        if (id === this.sequence) this.recentBusy.set(false);
      });
    try {
      const r = await this.api.get<DashboardData>('/reportes/dashboard', {
        sucursal_id: branch || undefined,
        zona_horaria: zone,
      });
      if (id === this.sequence) {
        this.summary.set(r);
        const missing = r.productos_mas_vendidos.filter((p) => !this.productNames()[p.producto_id]);
        void Promise.all(
          missing.map(async (p) => {
            try {
              const item = await this.api.get<CatalogEntry>('/productos/' + p.producto_id);
              this.productNames.update((names) => ({ ...names, [item.id]: item.nombre }));
            } catch {
              /* El ranking conserva el ID confirmado. */
            }
          }),
        );
      }
    } catch (e) {
      if (id === this.sequence) this.error.set(errorMessage(e));
    } finally {
      if (id === this.sequence) this.loading.set(false);
    }
  }
}
