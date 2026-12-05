import { ChangeDetectionStrategy, Component, input } from '@angular/core';
import { NavIcon } from '../icon/icon';

@Component({
  selector: 'dg-skeleton',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: ` <div
    class="skeleton"
    [attr.data-shape]="shape()"
    role="status"
    aria-label="Cargando información"
    aria-busy="true"
  >
    @for (row of lines; track row) {
      <div aria-hidden="true"><i></i><i></i><i></i></div>
    }
  </div>`,
  styles: [
    `
      :host {
        display: block;
      }
      .skeleton {
        display: grid;
        gap: 12px;
        padding: 16px;
      }
      .skeleton div {
        display: flex;
        gap: 6%;
        align-items: center;
        min-height: 42px;
        border-bottom: 1px solid var(--border);
      }
      i {
        border-radius: var(--radius-xs);
        height: 0.78rem;
        width: 30%;
        background: linear-gradient(
          100deg,
          var(--surface-soft) 25%,
          var(--surface-hover) 44%,
          var(--surface-soft) 65%
        );
        background-size: 220% 100%;
        animation: sweep 1.4s infinite;
      }
      i:first-child {
        width: 43%;
      }
      i:last-child {
        width: 14%;
      }
      [data-shape='cards'],
      [data-shape='dashboard'] {
        grid-template-columns: repeat(auto-fit, minmax(min(165px, 100%), 1fr));
      }
      [data-shape='cards'] div,
      [data-shape='dashboard'] div,
      [data-shape='detail'] div {
        border: 1px solid var(--border);
        border-radius: var(--radius-lg);
        padding: 16px;
        flex-flow: column;
        align-items: start;
        justify-content: center;
        gap: 14px;
      }
      [data-shape='cards'] i:first-child {
        width: 100%;
        height: 88px;
      }
      [data-shape='dashboard'] div:last-child {
        grid-column: 1/-1;
        height: 145px;
      }
      [data-shape='detail'] {
        grid-template-columns: 1fr 1fr;
      }
      [data-shape='filter'] {
        width: 180px;
        padding: 0;
      }
      [data-shape='filter'] div:not(:first-child),
      [data-shape='chart'] div:not(:first-child) {
        display: none;
      }
      [data-shape='chart'] div {
        height: 175px;
        align-items: end;
      }
      [data-shape='chart'] i {
        height: 70%;
        width: 25%;
      }
      [data-shape='chart'] i:nth-child(2) {
        height: 95%;
      }
      @keyframes sweep {
        to {
          background-position: -220% 0;
        }
      }
      @media (prefers-reduced-motion: reduce) {
        i {
          animation: none;
        }
      }
    `,
  ],
})
export class Skeleton {
  readonly shape = input<'table' | 'cards' | 'dashboard' | 'detail' | 'filter' | 'chart'>('table');
  readonly lines = [0, 1, 2, 3];
}

@Component({
  selector: 'dg-empty',
  imports: [NavIcon],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `<div class="blank">
    <span class="blank-icon"><dg-icon [name]="icon()" [size]="24" /></span>
    <strong>{{ title() }}</strong>
    <p>{{ description() }}</p>
    <ng-content />
  </div>`,
  styles: [
    `
      .blank {
        display: grid;
        justify-items: center;
        text-align: center;
        padding: 36px 16px;
        gap: 8px;
      }
      .blank-icon {
        display: grid;
        place-items: center;
        width: 48px;
        height: 48px;
        color: var(--accent);
        background: var(--soft-accent);
        border: 1px solid var(--border);
        border-radius: var(--radius-lg);
        margin-bottom: 4px;
      }
      .blank strong {
        color: var(--text);
        font-size: 0.94rem;
        font-weight: 620;
      }
      .blank p {
        color: var(--muted);
        margin: 0;
        max-width: 340px;
        font-size: 0.85rem;
        line-height: 1.5;
      }
    `,
  ],
})
export class EmptyState {
  readonly title = input.required<string>();
  readonly description = input.required<string>();
  readonly icon = input('search');
}
