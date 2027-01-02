import { ChangeDetectionStrategy, Component, computed, input, signal } from '@angular/core';

export interface AreaPoint {
  readonly label: string;
  readonly shortLabel: string;
  readonly value: number;
  readonly secondary?: string;
}

@Component({
  selector: 'dg-area-line-chart',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div
      class="chart-stage"
      role="img"
      [attr.aria-label]="ariaLabel()"
      (mouseleave)="activeIndex.set(null)"
    >
      <svg class="chart-svg" [attr.viewBox]="'0 0 ' + width + ' ' + height" preserveAspectRatio="none">
        <defs>
          <linearGradient [attr.id]="gradId" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stop-color="var(--chart-1)" stop-opacity="0.22" />
            <stop offset="100%" stop-color="var(--chart-1)" stop-opacity="0.01" />
          </linearGradient>
        </defs>

        <!-- Cuadrícula horizontal y etiquetas eje Y -->
        @for (tick of yTicks(); track tick.y) {
          <line
            class="grid-line"
            [attr.x1]="padL"
            [attr.x2]="width - padR"
            [attr.y1]="tick.y"
            [attr.y2]="tick.y"
          />
          <text class="axis-text" [attr.x]="padL - 8" [attr.y]="tick.y + 4" text-anchor="end">
            {{ tick.label }}
          </text>
        }

        <!-- Área animada -->
        @if (areaPath()) {
          <path
            class="area-fill"
            [attr.d]="areaPath()"
            [attr.fill]="'url(#' + gradId + ')'"
          />
        }

        <!-- Línea principal con trazado progresivo -->
        @if (linePath()) {
          <path class="line-stroke" [attr.d]="linePath()" />
        }

        <!-- Crosshair interactivo -->
        @if (activePoint(); as ap) {
          <line
            class="crosshair"
            [attr.x1]="ap.x"
            [attr.x2]="ap.x"
            [attr.y1]="padT"
            [attr.y2]="height - padB"
          />
          <circle class="point-halo" [attr.cx]="ap.x" [attr.cy]="ap.y" r="8" />
          <circle class="point-active" [attr.cx]="ap.x" [attr.cy]="ap.y" r="4" />
        }

        <!-- Puntos discretos cuando la serie es compacta -->
        @if (coords().length <= 16) {
          @for (pt of coords(); track pt.index) {
            <circle
              class="point-dot"
              [class.is-active]="activeIndex() === pt.index"
              [attr.cx]="pt.x"
              [attr.cy]="pt.y"
              r="3"
            />
          }
        }

        <!-- Zonas interactivas por punto -->
        @for (pt of coords(); track pt.index) {
          <rect
            role="img" class="hit-zone"
            [attr.x]="pt.hitX"
            [attr.y]="padT"
            [attr.width]="pt.hitW"
            [attr.height]="height - padT - padB"
            tabindex="0"
            [attr.aria-label]="pt.label + ': ' + formatCurrency(pt.value)"
            (mouseenter)="activeIndex.set(pt.index)"
            (focus)="activeIndex.set(pt.index)"
          />
        }

        <!-- Etiquetas eje X -->
        @for (tick of xTicks(); track tick.x) {
          <text
            class="axis-text"
            [attr.x]="tick.x"
            [attr.y]="height - 6"
            text-anchor="middle"
          >
            {{ tick.label }}
          </text>
        }
      </svg>

      <!-- Tooltip flotante interactivo -->
      @if (activePoint(); as ap) {
        <div
          class="chart-tooltip"
          [style.left.%]="ap.pctX"
          [class.align-right]="ap.pctX > 72"
          [class.align-left]="ap.pctX < 24"
        >
          <span class="tooltip-date">{{ ap.label }}</span>
          <strong class="tooltip-value">{{ formatCurrency(ap.value) }}</strong>
          @if (ap.secondary) {
            <small class="tooltip-sub">{{ ap.secondary }}</small>
          }
        </div>
      }
    </div>
  `,
  styles: [
    `
      :host {
        display: block;
        width: 100%;
      }
      .chart-stage {
        position: relative;
        width: 100%;
        height: 240px;
      }
      .chart-svg {
        display: block;
        width: 100%;
        height: 100%;
        overflow: visible;
      }
      .grid-line {
        stroke: var(--chart-grid);
        stroke-width: 1;
        stroke-dasharray: 3 3;
      }
      .axis-text {
        fill: var(--muted);
        font-size: 11px;
        font-family: var(--font-sans);
        font-variant-numeric: tabular-nums;
      }
      .area-fill {
        animation: dg-area-reveal var(--dur-chart, 620ms) var(--ease-out) both;
        transition: d 320ms var(--ease-out);
      }
      .line-stroke {
        fill: none;
        stroke: var(--chart-1);
        stroke-width: 2.25;
        stroke-linecap: round;
        stroke-linejoin: round;
        stroke-dasharray: 2200;
        stroke-dashoffset: 0;
        animation: dg-area-line-draw var(--dur-chart, 620ms) var(--ease-out) both;
      }
      @keyframes dg-area-line-draw {
        from {
          stroke-dashoffset: 2200;
        }
        to {
          stroke-dashoffset: 0;
        }
      }
      .point-dot {
        fill: var(--surface);
        stroke: var(--chart-1);
        stroke-width: 2;
        transition: r var(--dur-micro) ease;
      }
      .point-dot.is-active {
        r: 4.5;
      }
      .crosshair {
        stroke: var(--border-strong);
        stroke-width: 1;
        stroke-dasharray: 3 3;
        pointer-events: none;
      }
      .point-halo {
        fill: var(--chart-1);
        opacity: 0.14;
        pointer-events: none;
      }
      .point-active {
        fill: var(--chart-1);
        stroke: var(--surface);
        stroke-width: 2;
        pointer-events: none;
      }
      .hit-zone {
        fill: transparent;
        cursor: crosshair;
      }
      .hit-zone:focus-visible {
        outline: none;
      }
      .chart-tooltip {
        position: absolute;
        top: 6px;
        transform: translateX(-50%);
        pointer-events: none;
        z-index: 10;
        display: grid;
        gap: 2px;
        min-width: 138px;
        padding: 9px 12px;
        background: var(--surface);
        color: var(--text);
        border: 1px solid var(--border);
        border-radius: var(--radius);
        box-shadow: var(--shadow-md);
        animation: dg-scale-in 140ms var(--ease-out) both;
      }
      .chart-tooltip.align-right {
        transform: translateX(-92%);
      }
      .chart-tooltip.align-left {
        transform: translateX(-8%);
      }
      .tooltip-date {
        font-size: 0.7rem;
        color: var(--muted);
      }
      .tooltip-value {
        font-size: 0.94rem;
        font-weight: 680;
        font-variant-numeric: tabular-nums;
      }
      .tooltip-sub {
        font-size: 0.7rem;
        color: var(--muted);
      }
    `,
  ],
})
export class AreaLineChart {
  private static nextId = 0;
  readonly gradId = `dg-area-${++AreaLineChart.nextId}`;

  readonly points = input.required<readonly AreaPoint[]>();
  readonly ariaLabel = input('Gráfica de tendencia');

  readonly width = 680;
  readonly height = 240;
  readonly padL = 56;
  readonly padR = 14;
  readonly padT = 16;
  readonly padB = 28;

  readonly activeIndex = signal<number | null>(null);

  private readonly compactFmt = new Intl.NumberFormat('es-MX', {
    notation: 'compact',
    maximumFractionDigits: 1,
  });
  private readonly moneyFmt = new Intl.NumberFormat('es-MX', {
    style: 'currency',
    currency: 'MXN',
  });

  formatCurrency(value: number): string {
    return this.moneyFmt.format(value);
  }

  readonly maxValue = computed(() => {
    const rawMax = Math.max(0, ...this.points().map((p) => p.value));
    if (rawMax <= 0) return 100;
    const magnitude = Math.pow(10, Math.floor(Math.log10(rawMax)));
    return Math.ceil((rawMax * 1.1) / magnitude) * magnitude;
  });

  readonly yTicks = computed(() => {
    const max = this.maxValue();
    const plotH = this.height - this.padT - this.padB;
    return [1, 0.75, 0.5, 0.25, 0].map((ratio) => {
      const value = max * ratio;
      return {
        y: this.padT + plotH * (1 - ratio),
        label: value === 0 ? '$0' : '$' + this.compactFmt.format(value),
      };
    });
  });

  readonly coords = computed(() => {
    const pts = this.points();
    if (!pts.length) return [];
    const max = this.maxValue();
    const plotW = this.width - this.padL - this.padR;
    const plotH = this.height - this.padT - this.padB;
    const step = pts.length > 1 ? plotW / (pts.length - 1) : plotW;
    return pts.map((p, index) => {
      const x = pts.length > 1 ? this.padL + index * step : this.padL + plotW / 2;
      const y = this.padT + plotH - (p.value / max) * plotH;
      return {
        ...p,
        index,
        x,
        y,
        pctX: (x / this.width) * 100,
        hitX: Math.max(this.padL, x - step / 2),
        hitW: Math.max(12, step),
      };
    });
  });

  readonly linePath = computed(() => {
    const pts = this.coords();
    if (!pts.length) return '';
    if (pts.length === 1) return `M${pts[0].x},${pts[0].y}`;
    let d = `M${pts[0].x.toFixed(1)},${pts[0].y.toFixed(1)}`;
    for (let i = 1; i < pts.length; i++) {
      const prev = pts[i - 1];
      const curr = pts[i];
      const cx = ((prev.x + curr.x) / 2).toFixed(1);
      d += ` C${cx},${prev.y.toFixed(1)} ${cx},${curr.y.toFixed(1)} ${curr.x.toFixed(1)},${curr.y.toFixed(1)}`;
    }
    return d;
  });

  readonly areaPath = computed(() => {
    const pts = this.coords();
    if (pts.length < 2) return '';
    const baseline = this.height - this.padB;
    return `${this.linePath()} L${pts[pts.length - 1].x.toFixed(1)},${baseline} L${pts[0].x.toFixed(1)},${baseline} Z`;
  });

  readonly xTicks = computed(() => {
    const pts = this.coords();
    if (!pts.length) return [];
    const maxLabels = 7;
    if (pts.length <= maxLabels) {
      return pts.map((p) => ({ x: p.x, label: p.shortLabel }));
    }
    const stride = Math.ceil((pts.length - 1) / (maxLabels - 1));
    const result: { x: number; label: string }[] = [];
    for (let i = 0; i < pts.length; i += stride) {
      result.push({ x: pts[i].x, label: pts[i].shortLabel });
    }
    const last = pts[pts.length - 1];
    if (result[result.length - 1]?.x !== last.x) {
      result.push({ x: last.x, label: last.shortLabel });
    }
    return result;
  });

  readonly activePoint = computed(() => {
    const idx = this.activeIndex();
    const pts = this.coords();
    return idx !== null && pts[idx] ? pts[idx] : null;
  });
}
