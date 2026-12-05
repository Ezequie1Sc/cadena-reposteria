import { ChangeDetectionStrategy, Component, input, output } from '@angular/core';

export interface TabOption {
  id: string;
  label: string;
  badge?: string | number;
}

@Component({
  selector: 'dg-tabs',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div class="dg-tabs" role="tablist" [attr.aria-label]="ariaLabel()">
      @for (tab of items(); track tab.id) {
        <button
          type="button"
          role="tab"
          class="dg-tab"
          [class.active]="active() === tab.id"
          [attr.aria-selected]="active() === tab.id"
          (click)="selected.emit(tab.id)"
        >
          <span>{{ tab.label }}</span>
          @if (tab.badge !== undefined) {
            <span class="dg-tab-badge">{{ tab.badge }}</span>
          }
        </button>
      }
    </div>
  `,
  styles: [
    `
      :host {
        display: block;
      }
      .dg-tabs {
        display: flex;
        align-items: center;
        gap: 6px;
        overflow-x: auto;
        border-bottom: 1px solid var(--border);
      }
      .dg-tab {
        position: relative;
        display: inline-flex;
        align-items: center;
        gap: 7px;
        min-height: 40px;
        padding: 9px 12px 11px;
        border: 0;
        background: transparent;
        color: var(--muted);
        font-size: 0.84rem;
        font-weight: 520;
        white-space: nowrap;
      }
      .dg-tab:hover {
        color: var(--text);
      }
      .dg-tab.active {
        color: var(--text);
        font-weight: 630;
      }
      .dg-tab.active::after {
        content: '';
        position: absolute;
        left: 0;
        right: 0;
        bottom: -1px;
        height: 2px;
        border-radius: 2px;
        background: var(--primary);
      }
      .dg-tab-badge {
        padding: 1px 7px;
        border-radius: 999px;
        background: var(--surface-soft);
        color: var(--muted);
        font-size: 0.7rem;
        font-variant-numeric: tabular-nums;
      }
    `,
  ],
})
export class DgTabs {
  readonly items = input.required<readonly TabOption[]>();
  readonly active = input.required<string>();
  readonly ariaLabel = input('Secciones');
  readonly selected = output<string>();
}
