import {
  ChangeDetectionStrategy,
  Component,
  computed,
  effect,
  input,
  output,
  signal,
} from '@angular/core';
import { NavIcon } from '../icon/icon';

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

export type SkeletonShape =
  | 'table'
  | 'cards'
  | 'dashboard'
  | 'detail'
  | 'filter'
  | 'chart'
  | 'form'
  | 'image'
  | 'select'
  | 'map';

@Component({
  selector: 'dg-skeleton',
  host: { '[style.min-height]': 'height()', '[attr.aria-hidden]': 'decorative()?true:null' },
  imports: [EmptyState],
  changeDetection: ChangeDetectionStrategy.OnPush,
  styleUrl: './skeleton.css',
  template: `
    @switch (display()) {
      @case ('ready') {
        <ng-content />
      }
      @case ('empty') {
        <dg-empty [title]="emptyTitle()" [description]="emptyDescription()" />
      }
      @case ('error') {
        <div class="dg-stalled" [style.--dg-reserve]="height()">
          <p role="alert">
            {{ stalled() ? 'La carga está tardando más de lo esperado.' : errorMessage() }}
          </p>
          @if (retryable()) {
            <button type="button" class="btn" (click)="tryAgain()">Reintentar</button>
          }
        </div>
      }
      @case ('loading') {
        <div
          [class]="'dg-loading ' + shape()"
          role="status"
          [attr.aria-label]="label()"
          aria-busy="true"
          [style.--dg-reserve]="height()"
          [style.--dg-phase]="phase()"
          [style.--dg-shimmer]="period + 'ms'"
        >
          @for (row of lines(); track $index) {
            <div class="dg-line" aria-hidden="true"><i></i><i></i><i></i></div>
          }
        </div>
      }
    }
  `,
})
export class Skeleton {
  readonly shape = input<SkeletonShape>('table');
  readonly rows = input(4);
  readonly height = input<string | null>(null);
  readonly state = input<'loading' | 'ready' | 'empty' | 'error'>('loading');
  readonly label = input('Cargando información');
  readonly emptyTitle = input('Sin resultados');
  readonly emptyDescription = input('No hay datos para mostrar.');
  readonly errorMessage = input('No se pudo cargar la información.');
  readonly timeoutMs = input(20000);
  readonly retryable = input(false);
  readonly retry = output<void>();
  readonly decorative = input(false);
  private readonly attempt = signal(0);
  tryAgain() {
    this.attempt.update((value) => value + 1);
    this.retry.emit();
  }
  readonly stalled = signal(false);
  readonly display = computed(() =>
    this.state() === 'loading' && this.stalled() ? 'error' : this.state(),
  );
  readonly lines = computed(() =>
    Array.from({
      length: ['filter', 'chart', 'image', 'map', 'select'].includes(this.shape())
        ? 1
        : this.rows(),
    }),
  );
  readonly period = 1320;
  readonly phase = signal('0ms');
  constructor() {
    effect((cleanup) => {
      this.attempt();
      this.stalled.set(false);
      if (this.state() !== 'loading') return;
      this.phase.set(
        -(Number(document.timeline.currentTime ?? performance.now()) % this.period) + 'ms',
      );
      if (this.decorative()) return;
      const timer = setTimeout(() => this.stalled.set(true), this.timeoutMs());
      cleanup(() => clearTimeout(timer));
    });
  }
}
