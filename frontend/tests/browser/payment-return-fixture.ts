import { Component, signal } from '@angular/core';
import { bootstrapApplication } from '@angular/platform-browser';
import {
  PaymentSceneComponent,
  type PaymentPresentation,
} from '../../src/app/features/payment-return/payment-return';

@Component({
  selector: 'app-root',
  imports: [PaymentSceneComponent],
  template: `
    @if (visible()) {
      <dg-payment-scene [status]="status()" />
    }
    <div aria-label="Controles de prueba">
      @for (value of statuses; track value) {
        <button [attr.data-fixture]="value" (click)="status.set(value)">{{ value }}</button>
      }
      <button data-fixture="destroy" (click)="visible.set(false)">Desmontar</button>
    </div>
  `,
})
class PaymentReturnFixture {
  protected readonly statuses = ['verifying', 'pending', 'success', 'failure', 'unavailable'] as const;
  protected readonly status = signal<PaymentPresentation>('unavailable');
  protected readonly visible = signal(true);
}

void bootstrapApplication(PaymentReturnFixture);
