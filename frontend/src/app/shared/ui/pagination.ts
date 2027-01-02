import { ChangeDetectionStrategy, Component, input, output } from '@angular/core';
import { DgButton } from './button';

@Component({
  selector: 'dg-pagination',
  imports: [DgButton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <nav class="dg-pagination" aria-label="Paginación">
      <button
        type="button"
        dgButton="secondary"
        [disabled]="disabled() || !hasPrev()"
        (click)="prev.emit()"
      >
        ← {{ prevLabel() }}
      </button>
      @if (summary()) {
        <span class="dg-pagination-summary">{{ summary() }}</span>
      }
      <button
        type="button"
        dgButton="secondary"
        [disabled]="disabled() || !hasNext()"
        (click)="next.emit()"
      >
        {{ nextLabel() }} →
      </button>
    </nav>
  `,
  styles: [
    `
      :host {
        display: block;
      }
      .dg-pagination {
        display: flex;
        align-items: center;
        justify-content: space-between;
        flex-wrap: wrap;
        gap: 10px;
      }
      .dg-pagination-summary {
        font-size: 0.78rem;
        color: var(--muted);
        font-variant-numeric: tabular-nums;
      }
    `,
  ],
})
export class DgPagination {
  readonly hasPrev = input(false);
  readonly hasNext = input(false);
  readonly disabled = input(false);
  readonly summary = input('');
  readonly prevLabel = input('Anterior');
  readonly nextLabel = input('Siguiente');
  readonly prev = output<void>();
  readonly next = output<void>();
}
