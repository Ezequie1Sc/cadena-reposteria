
import {
  Component,
  computed,
  signal,
  OnInit,
} from '@angular/core';

import { RouterLink } from '@angular/router';

import { EMPLOYEE_NAV } from '../../core/config/navigation';
import { NavIcon } from '../../shared/components/icon/icon';
import { StorePage, Shift, Order } from './common';
import { AnimatedNumber } from '../../shared/charts/animated-number';
import { HorizontalBarChart, type BarDatum } from '../../shared/charts/bar-chart';

interface ShiftSummary {
  cobros: number;
  ventas_brutas: string;
  ventas_netas: string;
  devoluciones: string;
}

interface CashBalance {
  esperado: string;
}

@Component({
  imports: [RouterLink, NavIcon, AnimatedNumber, HorizontalBarChart],
  templateUrl: './home.html',
  styleUrl: './home.css',
})
export class Home extends StorePage implements OnInit {
  readonly links = computed(() =>
    EMPLOYEE_NAV.filter(
      (n) =>
        n.path !== 'inicio' &&
        (!n.permission || this.auth.can(n.permission)),
    ),
  );

  readonly shift = signal<Shift | null>(null);
  readonly summary = signal<ShiftSummary | null>(null);
  readonly balance = signal<CashBalance | null>(null);
  readonly orders = signal<Order[]>([]);

  readonly loaded = signal(false);
  readonly cashAvailable = signal(false);
  readonly ordersAvailable = signal(false);
  readonly cashError = signal(false);
  readonly ordersError = signal(false);

  readonly date = signal(new Date());

  readonly greeting = computed(() => {
    const hour = this.date().getHours();

    if (hour < 12) return 'Buenos días';
    if (hour < 19) return 'Buenas tardes';

    return 'Buenas noches';
  });

  readonly formattedDate = computed(() =>
    new Intl.DateTimeFormat('es-MX', {
      weekday: 'long',
      day: 'numeric',
      month: 'long',
      year: 'numeric',
    }).format(this.date()),
  );

  readonly hasShift = computed(
    () => this.shift()?.estado === 'ABIERTA',
  );

  readonly status = computed(() => {
    if (this.cashError()) return 'No disponible';
    if (!this.cashAvailable()) return 'Consultando turno';
    if (!this.hasShift()) return 'Sin turno abierto';

    return 'Turno abierto';
  });

  readonly salesTotal = computed(
    () => Number(this.summary()?.ventas_netas ?? 0),
  );

  readonly payments = computed(
    () => this.summary()?.cobros ?? 0,
  );

  readonly expectedCash = computed(
    () => Number(this.balance()?.esperado ?? 0),
  );

  readonly initialFund = computed(
    () => Number(this.shift()?.fondo ?? 0),
  );

  readonly shiftBars = computed<readonly BarDatum[]>(() => [
    { label: 'Fondo inicial', value: this.initialFund(), formattedValue: this.peso(this.initialFund()) },
    { label: 'Ventas brutas', value: Number(this.summary()?.ventas_brutas ?? 0), formattedValue: this.peso(this.summary()?.ventas_brutas ?? 0) },
    { label: 'Devoluciones', value: Number(this.summary()?.devoluciones ?? 0), formattedValue: this.peso(this.summary()?.devoluciones ?? 0) },
    { label: 'Efectivo esperado', value: this.expectedCash(), formattedValue: this.peso(this.expectedCash()) },
  ]);

  readonly chartData = computed(() => [
    {
      label: 'Fondo inicial',
      short: 'Fondo',
      value: this.initialFund(),
      color: 'fund',
    },
    {
      label: 'Ventas brutas',
      short: 'Ventas',
      value: Number(this.summary()?.ventas_brutas ?? 0),
      color: 'sales',
    },
    {
      label: 'Devoluciones',
      short: 'Devoluciones',
      value: Number(this.summary()?.devoluciones ?? 0),
      color: 'refunds',
    },
    {
      label: 'Efectivo esperado',
      short: 'Efectivo',
      value: this.expectedCash(),
      color: 'cash',
    },
  ]);

  readonly chartMax = computed(() => {
    const maximum = Math.max(
      0,
      ...this.chartData().map((item) => Math.abs(item.value)),
    );

    if (maximum === 0) return 100;

    const magnitude = Math.pow(
      10,
      Math.floor(Math.log10(maximum)),
    );

    return Math.ceil(maximum / magnitude) * magnitude;
  });

  readonly chartTicks = computed(() => {
    const max = this.chartMax();

    return [
      max,
      max * 0.75,
      max * 0.5,
      max * 0.25,
      0,
    ];
  });

  readonly descriptions: Record<string, string> = {
    pos: 'Registra una nueva venta',
    register: 'Registra una nueva venta',
    cash: 'Administra tu turno y efectivo',
    orders: 'Consulta y gestiona pedidos',
    payments: 'Comprueba los pagos recibidos',
    sales: 'Consulta tus ventas realizadas',
    profile: 'Administra tu información',
  };

  ngOnInit(): void {
    void this.refresh();
  }

  refresh() {
    return this.run(async () => {
      this.date.set(new Date());
      this.cashError.set(false);
      this.ordersError.set(false);

      const tasks: Promise<void>[] = [];

      if (this.auth.can('operar_caja')) {
        tasks.push(this.loadCash());
      }

      if (this.auth.can('gestionar_pedidos')) {
        tasks.push(this.loadOrders());
      }

      await Promise.all(tasks);

      this.loaded.set(true);
    });
  }

  private async loadCash(): Promise<void> {
    try {
      const shift = await this.api.get<Shift | null>(
        '/pos/sesiones/activa',
      );

      this.shift.set(shift);
      this.summary.set(null);
      this.balance.set(null);

      if (shift?.estado === 'ABIERTA') {
        const url = '/pos/sesiones/' + shift.id;

        const [summary, balance] = await Promise.all([
          this.api.get<ShiftSummary>(url + '/resumen'),
          this.api.get<CashBalance>(url + '/arqueo'),
        ]);

        this.summary.set(summary);
        this.balance.set(balance);
      }

      this.cashAvailable.set(true);
    } catch {
      this.cashError.set(true);
      this.cashAvailable.set(false);
      this.summary.set(null);
      this.balance.set(null);
    }
  }

  private async loadOrders(): Promise<void> {
    try {
      const response = await this.api.get<{
        pedidos: Order[];
      }>('/pedidos', {
        limit: 5,
      });

      this.orders.set(response.pedidos);
      this.ordersAvailable.set(true);
    } catch {
      this.ordersError.set(true);
      this.ordersAvailable.set(false);
    }
  }

  barHeight(value: number): number {
    return Math.min(
      100,
      Math.max(
        0,
        (Math.abs(value) / this.chartMax()) * 100,
      ),
    );
  }

  description(path: string): string {
    return this.descriptions[path] ?? 'Abrir módulo';
  }

  isPos(label: string): boolean {
    return label.toLowerCase() === 'punto de venta';
  }

  orderStatus(status: string): string {
    const labels: Record<string, string> = {
      PENDIENTE: 'Pendiente',
      CONFIRMADO: 'Confirmado',
      EN_PREPARACION: 'En preparación',
      LISTO: 'Listo',
      ENTREGADO: 'Entregado',
      CANCELADO: 'Cancelado',
      COMPLETADO: 'Completado',
    };

    return labels[status] ?? status.replaceAll('_', ' ');
  }

  orderTone(status: string): string {
    if (
      ['ENTREGADO', 'COMPLETADO', 'LISTO'].includes(status)
    ) {
      return 'success';
    }

    if (status === 'CANCELADO') {
      return 'danger';
    }

    if (
      ['CONFIRMADO', 'EN_PREPARACION'].includes(status)
    ) {
      return 'info';
    }

    return 'neutral';
  }
}
