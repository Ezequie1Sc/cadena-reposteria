import { ChangeDetectionStrategy, Component, computed, input } from '@angular/core';

export type BadgeTone = 'neutral' | 'positive' | 'negative' | 'warning' | 'info' | 'accent';

@Component({
  selector: 'dg-badge',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `<span [class]="classes()"><ng-content /></span>`,
  styles: [
    `
      :host {
        display: inline-flex;
      }
      .dg-badge {
        display: inline-flex;
        align-items: center;
        gap: 6px;
        padding: 3px 9px;
        border-radius: 999px;
        font-size: 0.72rem;
        font-weight: 590;
        line-height: 1.35;
        white-space: nowrap;
        border: 1px solid transparent;
      }
      .dg-badge.neutral {
        background: var(--surface-soft);
        color: var(--muted);
        border-color: var(--border);
      }
      .dg-badge.accent {
        background: var(--soft-accent);
        color: var(--text);
        border-color: var(--border);
      }
      .dg-badge.positive {
        background: var(--positive-soft);
        color: var(--positive);
        border-color: color-mix(in srgb, var(--positive) 22%, transparent);
      }
      .dg-badge.negative {
        background: var(--negative-soft);
        color: var(--negative);
        border-color: color-mix(in srgb, var(--negative) 22%, transparent);
      }
      .dg-badge.warning {
        background: var(--warning-soft);
        color: var(--warning);
        border-color: color-mix(in srgb, var(--warning) 24%, transparent);
      }
      .dg-badge.info {
        background: var(--info-soft);
        color: var(--info);
        border-color: color-mix(in srgb, var(--info) 22%, transparent);
      }
    `,
  ],
})
export class DgBadge {
  readonly tone = input<BadgeTone>('neutral');
  readonly classes = computed(() => `dg-badge ${this.tone()}`);
}
