import { ChangeDetectionStrategy, Component, computed, input, signal } from '@angular/core';

export interface DonutSlice {
  readonly label: string;
  readonly value: number;
  readonly formatted: string;
}

@Component({
  selector: 'dg-donut-chart',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div class="donut-wrap" role="img" [attr.aria-label]="ariaLabel()">
      <div class="donut-ring-box">
        <svg viewBox="0 0 160 160" class="donut-svg">
          <circle class="donut-bg" cx="80" cy="80" r="60" />
          @for (seg of segments(); track seg.label; let i = $index) {
            <circle
              class="donut-seg"
              [class.dimmed]="active() !== null && active() !== i"
              [class.focused]="active() === i"
              cx="80"
              cy="80"
              r="60"
              [attr.stroke]="seg.color"
              [attr.stroke-dasharray]="seg.dashArray"
              [attr.stroke-dashoffset]="seg.dashOffset"
              (mouseenter)="active.set(i)"
              (mouseleave)="active.set(null)"
            />
          }
        </svg>
        <div class="donut-center">
          <small>{{ centerLabel() }}</small>
          <strong>{{ centerValue() }}</strong>
        </div>
      </div>

      <ul class="donut-legend">
        @for (seg of segments(); track seg.label; let i = $index) {
          <li
            [class.active]="active() === i"
            (mouseenter)="active.set(i)"
            (mouseleave)="active.set(null)"
          >
            <span class="legend-dot" [style.background]="seg.color"></span>
            <span class="legend-name">{{ seg.label }}</span>
            <span class="legend-pct">{{ seg.pct }}%</span>
            <strong>{{ seg.formatted }}</strong>
          </li>
        }
      </ul>
    </div>
  `,
  styles: [
    `
      :host {
        display: block;
      }
      .donut-wrap {
        display: grid;
        grid-template-columns: 156px minmax(0, 1fr);
        align-items: center;
        gap: 20px;
      }
      .donut-ring-box {
        position: relative;
        width: 156px;
        height: 156px;
        margin: 0 auto;
      }
      .donut-svg {
        width: 100%;
        height: 100%;
        transform: rotate(-90deg);
      }
      .donut-bg {
        fill: none;
        stroke: var(--surface-soft);
        stroke-width: 18;
      }
      .donut-seg {
        fill: none;
        stroke-width: 18;
        stroke-linecap: butt;
        cursor: pointer;
        transition:
          stroke-dasharray 500ms var(--ease-out),
          stroke-dashoffset 500ms var(--ease-out),
          opacity var(--dur-micro) ease,
          stroke-width var(--dur-micro) ease;
        animation: dg-fade-up 420ms var(--ease-out) both;
      }
      .donut-seg.dimmed {
        opacity: 0.35;
      }
      .donut-seg.focused {
        stroke-width: 21;
      }
      .donut-center {
        position: absolute;
        inset: 0;
        display: grid;
        place-content: center;
        text-align: center;
        pointer-events: none;
        padding: 16px;
      }
      .donut-center small {
        font-size: 0.68rem;
        color: var(--muted);
      }
      .donut-center strong {
        font-size: 0.96rem;
        font-weight: 700;
        letter-spacing: -0.03em;
        font-variant-numeric: tabular-nums;
        color: var(--text);
      }
      .donut-legend {
        list-style: none;
        margin: 0;
        padding: 0;
        display: grid;
        gap: 8px;
      }
      .donut-legend li {
        display: flex;
        align-items: center;
        gap: 8px;
        padding: 5px 8px;
        border-radius: var(--radius-xs);
        font-size: 0.8rem;
        transition: background-color var(--dur-micro) ease;
      }
      .donut-legend li.active {
        background: var(--surface-soft);
      }
      .legend-dot {
        width: 9px;
        height: 9px;
        border-radius: 999px;
        flex-shrink: 0;
      }
      .legend-name {
        flex: 1;
        min-width: 0;
        overflow: hidden;
        text-overflow: ellipsis;
        white-space: nowrap;
        color: var(--text);
      }
      .legend-pct {
        color: var(--muted);
        font-size: 0.74rem;
        font-variant-numeric: tabular-nums;
      }
      .donut-legend strong {
        font-variant-numeric: tabular-nums;
        font-weight: 620;
      }
      @media (max-width: 520px) {
        .donut-wrap {
          grid-template-columns: 1fr;
        }
      }
    `,
  ],
})
export class DonutChart {
  readonly slices = input.required<readonly DonutSlice[]>();
  readonly totalLabel = input('Total');
  readonly totalFormatted = input('');
  readonly ariaLabel = input('Distribución porcentual');

  readonly active = signal<number | null>(null);
  private readonly colors = [
    'var(--chart-1)',
    'var(--chart-2)',
    'var(--chart-3)',
    'var(--chart-4)',
    'var(--chart-5)',
  ];
  private readonly circumference = 2 * Math.PI * 60;

  readonly segments = computed(() => {
    const list = this.slices().filter((s) => s.value > 0);
    const total = list.reduce((sum, s) => sum + s.value, 0);
    let offset = 0;
    return list.map((s, i) => {
      const fraction = total > 0 ? s.value / total : 0;
      const length = fraction * this.circumference;
      const seg = {
        ...s,
        pct: Math.round(fraction * 100),
        color: this.colors[i % this.colors.length],
        dashArray: `${Math.max(0, length - 1.5).toFixed(2)} ${this.circumference.toFixed(2)}`,
        dashOffset: (-offset).toFixed(2),
      };
      offset += length;
      return seg;
    });
  });

  readonly centerLabel = computed(() => {
    const idx = this.active();
    const list = this.segments();
    return idx !== null && list[idx] ? list[idx].label : this.totalLabel();
  });

  readonly centerValue = computed(() => {
    const idx = this.active();
    const list = this.segments();
    return idx !== null && list[idx] ? list[idx].formatted : this.totalFormatted();
  });
}
