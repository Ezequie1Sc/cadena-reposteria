import { ChangeDetectionStrategy, Component, computed, input } from '@angular/core';

@Component({
  selector: 'dg-sparkline',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    @if (points().length >= 2) {
      <svg
        class="dg-spark"
        viewBox="0 0 120 34"
        preserveAspectRatio="none"
        aria-hidden="true"
      >
        <defs>
          <linearGradient [attr.id]="gradId" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" [attr.stop-color]="strokeColor()" stop-opacity="0.22" />
            <stop offset="100%" [attr.stop-color]="strokeColor()" stop-opacity="0" />
          </linearGradient>
        </defs>
        <path class="dg-spark-area" [attr.d]="areaPath()" [attr.fill]="'url(#' + gradId + ')'" />
        <path
          class="dg-spark-line"
          [attr.d]="linePath()"
          [attr.stroke]="strokeColor()"
        />
        @if (lastPoint(); as pt) {
          <circle
            class="dg-spark-dot"
            [attr.cx]="pt.x"
            [attr.cy]="pt.y"
            r="2.6"
            [attr.fill]="strokeColor()"
          />
        }
      </svg>
    }
  `,
  styles: [
    `
      :host {
        display: block;
        width: 100%;
        height: 34px;
      }
      .dg-spark {
        display: block;
        width: 100%;
        height: 100%;
        overflow: visible;
      }
      .dg-spark-line {
        fill: none;
        stroke-width: 1.8;
        stroke-linecap: round;
        stroke-linejoin: round;
        stroke-dasharray: 260;
        stroke-dashoffset: 0;
        animation: dg-spark-draw var(--dur-chart, 620ms) var(--ease-out) both;
      }
      .dg-spark-area {
        animation: dg-area-reveal var(--dur-chart, 620ms) var(--ease-out) both;
      }
      .dg-spark-dot {
        animation: dg-fade-up 360ms 260ms var(--ease-out) both;
      }
      @keyframes dg-spark-draw {
        from {
          stroke-dashoffset: 260;
        }
        to {
          stroke-dashoffset: 0;
        }
      }
    `,
  ],
})
export class SparklineChart {
  private static nextId = 0;
  readonly gradId = `dg-sp-${++SparklineChart.nextId}`;

  readonly values = input.required<readonly number[]>();
  readonly tone = input<'default' | 'positive' | 'negative'>('default');

  readonly strokeColor = computed(() => {
    switch (this.tone()) {
      case 'positive':
        return 'var(--positive)';
      case 'negative':
        return 'var(--negative)';
      default:
        return 'var(--chart-1)';
    }
  });

  readonly points = computed(() => {
    const vals = this.values();
    if (vals.length < 2) return [];
    const min = Math.min(...vals);
    const max = Math.max(...vals);
    const span = max - min || 1;
    const w = 116;
    const h = 26;
    return vals.map((v, i) => ({
      x: 2 + (i / (vals.length - 1)) * w,
      y: 4 + h - ((v - min) / span) * h,
    }));
  });

  readonly linePath = computed(() => {
    const pts = this.points();
    if (!pts.length) return '';
    return pts.map((p, i) => `${i === 0 ? 'M' : 'L'}${p.x.toFixed(1)},${p.y.toFixed(1)}`).join(' ');
  });

  readonly areaPath = computed(() => {
    const pts = this.points();
    if (!pts.length) return '';
    const line = this.linePath();
    const last = pts[pts.length - 1];
    const first = pts[0];
    return `${line} L${last.x.toFixed(1)},33 L${first.x.toFixed(1)},33 Z`;
  });

  readonly lastPoint = computed(() => {
    const pts = this.points();
    return pts.length ? pts[pts.length - 1] : null;
  });
}
