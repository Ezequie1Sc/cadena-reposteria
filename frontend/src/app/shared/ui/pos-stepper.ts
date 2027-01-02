import { ChangeDetectionStrategy, Component, input } from '@angular/core';

@Component({
  selector: 'dg-pos-stepper',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <nav class="stepper" aria-label="Etapas del punto de venta">
      <div class="step" [class.active]="step() === 1" [class.done]="step() > 1">
        <span class="step-dot" aria-hidden="true">
          @if (step() > 1) {
            <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round">
              <path d="m5 12 4 4L19 6" />
            </svg>
          } @else {
            1
          }
        </span>
        <span class="step-label">Productos</span>
      </div>

      <div class="connector" [class.filled]="step() > 1" aria-hidden="true"><i></i></div>

      <div class="step" [class.active]="step() === 2" [class.done]="step() > 2">
        <span class="step-dot" aria-hidden="true">
          @if (step() > 2) {
            <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round">
              <path d="m5 12 4 4L19 6" />
            </svg>
          } @else {
            2
          }
        </span>
        <span class="step-label">Cobrar</span>
      </div>

      <div class="connector" [class.filled]="step() > 2" aria-hidden="true"><i></i></div>

      <div class="step" [class.active]="step() === 3">
        <span class="step-dot" aria-hidden="true">3</span>
        <span class="step-label">Ticket</span>
      </div>
    </nav>
  `,
  styles: [
    `
      :host {
        display: block;
      }
      .stepper {
        display: flex;
        align-items: center;
        gap: 12px;
        width: 100%;
        padding: 4px 0;
      }
      .step {
        display: inline-flex;
        align-items: center;
        gap: 8px;
        color: var(--muted);
        font-size: 0.84rem;
        font-weight: 520;
        white-space: nowrap;
        transition: color var(--dur-control) var(--ease-out);
      }
      .step-dot {
        display: inline-grid;
        place-items: center;
        width: 24px;
        height: 24px;
        border-radius: 999px;
        border: 1.5px solid var(--border-strong);
        background: var(--surface);
        color: var(--muted);
        font-size: 0.72rem;
        font-weight: 680;
        font-variant-numeric: tabular-nums;
        transition:
          background-color var(--dur-control) var(--ease-out),
          border-color var(--dur-control) var(--ease-out),
          color var(--dur-control) var(--ease-out);
      }
      .step.active {
        color: var(--text);
        font-weight: 660;
      }
      .step.active .step-dot {
        background: var(--primary);
        border-color: var(--primary);
        color: var(--primary-foreground);
      }
      .step.done {
        color: var(--positive);
        font-weight: 580;
      }
      .step.done .step-dot {
        background: var(--positive-soft);
        border-color: var(--positive);
        color: var(--positive);
      }
      .connector {
        flex: 1;
        min-width: 20px;
        height: 2px;
        border-radius: 999px;
        background: var(--border);
        overflow: hidden;
      }
      .connector i {
        display: block;
        height: 100%;
        width: 0%;
        background: var(--positive);
        transition: width 360ms var(--ease-out);
      }
      .connector.filled i {
        width: 100%;
      }
      @media (max-width: 480px) {
        .stepper {
          gap: 6px;
        }
        .connector {
          min-width: 0;
        }
        .step {
          font-size: 0.76rem;
          gap: 6px;
        }
      }
    `,
  ],
})
export class PosStepperComponent {
  readonly step = input<1 | 2 | 3>(1);
}
