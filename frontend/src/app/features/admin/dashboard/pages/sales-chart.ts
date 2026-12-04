import { Component, ElementRef, DestroyRef, effect, inject, input, viewChild } from '@angular/core';
import uPlot from 'uplot';
import { formatMoney } from '../../reports/report-models';
@Component({
  selector: 'dg-sales-chart',
  template: '<div #host></div>',
  styles: [':host{display:block;min-width:0}'],
})
export class SalesChart {
  rows = input.required<{ date: string; total: string }[]>();
  host = viewChild.required<ElementRef<HTMLElement>>('host');
  constructor() {
    const destroy = inject(DestroyRef);
    effect((cleanup) => {
      const root = this.host().nativeElement,
        rows = this.rows();
      const data: uPlot.AlignedData = [rows.map((_, i) => i), rows.map((row) => Number(row.total))];
      let plot: uPlot | undefined;
      const draw = () => {
        if (destroy.destroyed || root.clientWidth < 1) return;
        plot?.destroy();
        const css = getComputedStyle(root),
          line = css.getPropertyValue('--text').trim(),
          grid = css.getPropertyValue('--border').trim(),
          muted = css.getPropertyValue('--muted').trim();
        plot = new uPlot(
          {
            width: root.clientWidth,
            height: 200,
            scales: { x: { time: false } },
            cursor: { drag: { x: false, y: false } },
            legend: { show: true },
            series: [
              { label: 'Fecha', value: (_, v) => rows[Math.round(v)]?.date ?? '—' },
              {
                label: 'Ventas',
                stroke: line,
                width: 2,
                fill: line + '18',
                points: { show: false },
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
                size: 55,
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
