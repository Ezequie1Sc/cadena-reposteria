import { DOCUMENT } from '@angular/common';
import {
  ChangeDetectionStrategy,
  Component,
  computed,
  effect,
  inject,
  input,
  signal,
  untracked,
} from '@angular/core';
import { MOBILE_RETURN } from './mobile-return.config';

export type PaymentPresentation = 'verifying' | 'pending' | 'success' | 'failure' | 'unavailable';

const messages = {
  verifying: { title: 'Pago en proceso', description: 'Estamos esperando la confirmación de tu pago.' },
  pending: { title: 'Pago en proceso', description: 'Estamos esperando la confirmación de tu pago.' },
  success: { title: '¡Pago exitoso!', description: 'Gracias por tu compra.' },
  failure: { title: 'Pago rechazado', description: 'No pudimos completar tu pago.' },
  unavailable: {
    title: 'Pago sin confirmar',
    description: 'Todavía no pudimos confirmar el estado de tu pago.',
  },
} satisfies Record<PaymentPresentation, { title: string; description: string }>;

@Component({
  selector: 'dg-payment-scene',
  templateUrl: './payment-return.html',
  styleUrl: './payment-return.css',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class PaymentSceneComponent {
  // The presentation input is reserved for a trusted payment-status adapter.
  readonly status = input<PaymentPresentation>('unavailable');
  protected readonly shown = signal<PaymentPresentation>('unavailable');
  protected readonly leaving = signal(false);
  protected readonly message = computed(() => messages[this.shown()]);
  protected readonly appLink = MOBILE_RETURN.appLink;
  private readonly document = inject(DOCUMENT);

  constructor() {
    effect((onCleanup) => {
      const next = this.status();
      const current = untracked(this.shown);
      const reduced = this.document.defaultView?.matchMedia('(prefers-reduced-motion: reduce)').matches;

      if (next === current || (next !== 'success' && next !== 'failure') || reduced) {
        this.leaving.set(false);
        this.shown.set(next);
        return;
      }

      this.leaving.set(true);
      const timer = setTimeout(() => {
        this.shown.set(next);
        this.leaving.set(false);
      }, 250);
      onCleanup(() => clearTimeout(timer));
    });
  }
}

@Component({
  selector: 'dg-payment-return',
  imports: [PaymentSceneComponent],
  // Public redirect aliases contain no authorized payment status.
  template: '<dg-payment-scene />',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class PaymentReturnPage {}
