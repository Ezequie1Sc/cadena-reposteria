import {
  ChangeDetectionStrategy,
  Component,
  ElementRef,
  DestroyRef,
  effect,
  inject,
  input,
  viewChild,
} from '@angular/core';
import uPlot from 'uplot';
import { formatMoney } from '../../reports/report-models';

@Component({
  selector: 'dg-sales-chart',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: '<div #host></div>',
  styles: [':host{display:block;min-width:0}'],
})
export class SalesChart {
  readonly rows = input.required<{ date: string; total: string }[]>();
  readonly host = viewChild.required<ElementRef<HTMLElement>>('host');

  constructor() {
    const destroy = inject(DestroyRef);
    effect((cleanup) => {
      const root = this.host().nativeElement;
      const rows = this.rows();
      const data: uPlot.AlignedData = [rows.map((_, i) => i), rows.map((row) => Number(row.total))];
      let plot: uPlot | undefined;
      const draw = () => {
        if (destroy.destroyed || root.clientWidth < 1) return;
        plot?.destroy();
        const css = getComputedStyle(root);
        const line = css.getPropertyValue('--accent').trim() || '#8c5a3c';
        const grid = css.getPropertyValue('--border').trim() || '#e7e2dc';
        const muted = css.getPropertyValue('--muted').trim() || '#665d56';
        plot = new uPlot(
          {
            width: root.clientWidth,
            height: 210,
            scales: { x: { time: false } },
            cursor: { drag: { x: false, y: false } },
            legend: { show: true },
            series: [
              { label: 'Fecha', value: (_, v) => rows[Math.round(v)]?.date ?? '—' },
              {
                label: 'Ventas',
                stroke: line,
                width: 2.25,
                fill: line + '1c',
                points: { show: true, size: 5, fill: line, stroke: line },
                value: (_, v) => (v == null ? '—' : formatMoney(String(v))),
              },
            ],
            axes: [
              {
                stroke: muted,
                grid: { show: false },
                ticks: { show: false },
                values: (_, ticks) => ticks.map((i) => rows[i]?.date.slice(5) ?? ''),
              },
              {
                stroke: muted,
                size: 56,
                grid: { stroke: grid },
                ticks: { show: false },
                values: (_, ticks) =>
                  ticks.map((i) =>
                    new Intl.NumberFormat('es-MX', { notation: 'compact' }).format(i),
                  ),
              },
            ],
          },
          data,
          root,
        );
      };
      const size = new ResizeObserver(draw);
      size.observe(root);
      const theme = new MutationObserver(draw);
      theme.observe(document.documentElement, {
        attributes: true,
        attributeFilter: ['data-theme'],
      });
      cleanup(() => {
        size.disconnect();
        theme.disconnect();
        plot?.destroy();
      });
    });
  }
}
