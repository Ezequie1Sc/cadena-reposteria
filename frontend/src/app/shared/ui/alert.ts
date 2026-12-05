import { ChangeDetectionStrategy, Component, computed, input } from '@angular/core';
import { NavIcon } from '../components/icon/icon';

export type AlertTone = 'info' | 'positive' | 'negative' | 'warning';

@Component({
  selector: 'dg-alert',
  imports: [NavIcon],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div
      [class]="classes()"
      [attr.role]="tone() === 'negative' ? 'alert' : 'status'"
    >
      <dg-icon class="dg-alert-icon" [name]="iconName()" [size]="18" />
      <div class="dg-alert-body">
        @if (title()) {
          <strong>{{ title() }}</strong>
        }
        <div class="dg-alert-content"><ng-content /></div>
      </div>
    </div>
  `,
  styles: [
    `
      :host {
        display: block;
      }
      .dg-alert {
        display: flex;
        align-items: flex-start;
        gap: 11px;
        padding: 12px 15px;
        border-radius: var(--radius);
        border: 1px solid var(--border);
        font-size: 0.84rem;
        line-height: 1.5;
      }
      .dg-alert-icon {
        margin-top: 1px;
      }
      .dg-alert-body {
        display: grid;
        gap: 2px;
        min-width: 0;
        flex: 1;
      }
      .dg-alert-body strong {
        font-size: 0.85rem;
        font-weight: 630;
      }
      .dg-alert.info {
        background: var(--info-soft);
        color: var(--info);
        border-color: color-mix(in srgb, var(--info) 24%, var(--border));
      }
      .dg-alert.positive {
        background: var(--positive-soft);
        color: var(--positive);
        border-color: color-mix(in srgb, var(--positive) 24%, var(--border));
      }
      .dg-alert.negative {
        background: var(--negative-soft);
        color: var(--negative);
        border-color: color-mix(in srgb, var(--negative) 28%, var(--border));
      }
      .dg-alert.warning {
        background: var(--warning-soft);
        color: var(--warning);
        border-color: color-mix(in srgb, var(--warning) 28%, var(--border));
      }
    `,
  ],
})
export class DgAlert {
  readonly tone = input<AlertTone>('info');
  readonly title = input('');
  readonly classes = computed(() => `dg-alert ${this.tone()}`);
  readonly iconName = computed(() => {
    switch (this.tone()) {
      case 'positive':
        return 'success';
      case 'negative':
        return 'error';
      case 'warning':
        return 'warning';
      default:
        return 'info';
    }
  });
}
