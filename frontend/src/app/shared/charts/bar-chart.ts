import { ChangeDetectionStrategy, Component, computed, input, signal } from '@angular/core';

export interface BarDatum {
  readonly label: string;
  readonly value: number;
  readonly formattedValue: string;
  readonly badge?: string;
}

@Component({
  selector: 'dg-bar-chart',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div
      class="bar-list"
      role="list"
      [attr.aria-label]="ariaLabel()"
    >
      @for (row of bars(); track row.label; let i = $index) {
        <div
          class="bar-item"
          role="listitem"
          tabindex="0"
          [class.hovered]="hovered() === i"
          [style.--delay.ms]="i * 45"
          (mouseenter)="hovered.set(i)"
          (mouseleave)="hovered.set(null)"
          (focus)="hovered.set(i)"
          (blur)="hovered.set(null)"
        >
          <div class="bar-meta">
            <div class="bar-label-group">
              @if (ranked()) {
                <span class="bar-rank">{{ i + 1 }}</span>
              }
              <span class="bar-name">{{ row.label }}</span>
              @if (row.badge) {
                <span class="bar-badge">{{ row.badge }}</span>
              }
            </div>
            <strong class="bar-val">{{ row.formattedValue }}</strong>
          </div>
          <div class="bar-track" aria-hidden="true">
            <div class="bar-fill" [style.width.%]="row.pct"></div>
          </div>
        </div>
      }
    </div>
  `,
  styles: [
    `
      :host {
        display: block;
      }
      .bar-list {
        display: grid;
        gap: 13px;
      }
      .bar-item {
        display: grid;
        gap: 7px;
        padding: 7px 9px;
        margin: 0 -9px;
        border-radius: var(--radius-sm);
        transition: background-color var(--dur-micro) ease;
      }
      .bar-item:hover,
      .bar-item.hovered {
        background: var(--surface-soft);
      }
      .bar-meta {
        display: flex;
        align-items: center;
        justify-content: space-between;
        gap: 12px;
        min-width: 0;
      }
      .bar-label-group {
        display: flex;
        align-items: center;
        gap: 8px;
        min-width: 0;
        flex: 1;
      }
      .bar-rank {
        display: inline-grid;
        place-items: center;
        width: 22px;
        height: 22px;
        flex-shrink: 0;
        border-radius: 6px;
        background: var(--surface-soft);
        border: 1px solid var(--border);
        color: var(--muted);
        font-size: 0.7rem;
        font-weight: 650;
        font-variant-numeric: tabular-nums;
      }
      .bar-name {
        font-size: 0.84rem;
        font-weight: 580;
        color: var(--text);
        overflow: hidden;
        text-overflow: ellipsis;
        white-space: nowrap;
      }
      .bar-badge {
        flex-shrink: 0;
        padding: 2px 7px;
        border-radius: 999px;
        background: var(--soft-accent);
        color: var(--muted);
        font-size: 0.7rem;
        font-weight: 540;
        font-variant-numeric: tabular-nums;
        white-space: nowrap;
      }
      .bar-val {
        flex-shrink: 0;
        font-size: 0.84rem;
        font-weight: 660;
        color: var(--text);
        font-variant-numeric: tabular-nums;
      }
      .bar-track {
        width: 100%;
        height: 7px;
        border-radius: 999px;
        background: var(--surface-soft);
        overflow: hidden;
      }
      .bar-fill {
        height: 100%;
        border-radius: 999px;
        background: var(--chart-1);
        transform-origin: left center;
        transition: width 460ms var(--ease-out);
        animation: dg-bar-grow-x var(--dur-chart, 620ms) var(--delay, 0ms) var(--ease-out) both;
      }
    `,
  ],
})
export class HorizontalBarChart {
  readonly items = input.required<readonly BarDatum[]>();
  readonly ranked = input(false);
  readonly ariaLabel = input('Gráfica de barras horizontales');
  readonly hovered = signal<number | null>(null);

  readonly bars = computed(() => {
    const list = this.items();
    const max = Math.max(0, ...list.map((item) => item.value));
    return list.map((item) => ({
      ...item,
      pct: max > 0 ? Math.max(4, (item.value / max) * 100) : 0,
    }));
  });
}
