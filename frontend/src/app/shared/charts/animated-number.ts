import {
  ChangeDetectionStrategy,
  Component,
  DestroyRef,
  effect,
  inject,
  input,
  signal,
  untracked,
} from '@angular/core';

@Component({
  selector: 'dg-animated-number',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `<span class="dg-anim-num">{{ formatted() }}</span>`,
  styles: [
    `
      :host {
        display: inline;
      }
      .dg-anim-num {
        font-variant-numeric: tabular-nums;
      }
    `,
  ],
})
export class AnimatedNumber {
  readonly value = input.required<number>();
  readonly format = input<'integer' | 'currency'>('integer');
  readonly duration = input(520);

  private readonly display = signal(0);
  private frameId: number | null = null;
  private initialized = false;

  private readonly intFmt = new Intl.NumberFormat('es-MX', {
    maximumFractionDigits: 0,
  });
  private readonly moneyFmt = new Intl.NumberFormat('es-MX', {
    style: 'currency',
    currency: 'MXN',
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  });

  readonly formatted = () => {
    const val = this.display();
    return this.format() === 'currency'
      ? this.moneyFmt.format(val)
      : this.intFmt.format(Math.round(val));
  };

  constructor() {
    const destroyRef = inject(DestroyRef);
    destroyRef.onDestroy(() => {
      if (this.frameId !== null) cancelAnimationFrame(this.frameId);
    });

    effect(() => {
      const target = Number.isFinite(this.value()) ? this.value() : 0;
      const ms = this.duration();
      untracked(() => this.animateTo(target, ms));
    });
  }

  private animateTo(target: number, ms: number): void {
    if (this.frameId !== null) {
      cancelAnimationFrame(this.frameId);
      this.frameId = null;
    }

    const reduced =
      typeof window !== 'undefined' &&
      window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;

    if (reduced || ms <= 0 || typeof requestAnimationFrame === 'undefined') {
      this.display.set(target);
      this.initialized = true;
      return;
    }

    const from = this.initialized ? this.display() : 0;
    this.initialized = true;
    if (from === target) {
      this.display.set(target);
      return;
    }

    const start = performance.now();
    const tick = (now: number) => {
      const progress = Math.min(1, (now - start) / ms);
      const eased = 1 - Math.pow(1 - progress, 3);
      this.display.set(from + (target - from) * eased);
      if (progress < 1) {
        this.frameId = requestAnimationFrame(tick);
      } else {
        this.display.set(target);
        this.frameId = null;
      }
    };
    this.frameId = requestAnimationFrame(tick);
  }
}
