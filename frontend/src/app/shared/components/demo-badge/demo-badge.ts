import { ChangeDetectionStrategy, Component } from '@angular/core';
import { demoEnvironment } from '../../../core/config/api-config';

/** Distintivo discreto del ambiente de demostración. No se renderiza en el build comercial. */
@Component({
  selector: 'dg-demo-badge',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    @if (visible) {
      <p class="demo-badge" role="note" aria-label="Ambiente de demostración. Los pagos electrónicos son simulados con Mercado Pago Sandbox.">
        <span class="dot" aria-hidden="true"></span>
        <strong>Demostración</strong>
        <span class="sep" aria-hidden="true">·</span>
        <span>Pagos simulados con Mercado Pago Sandbox</span>
      </p>
    }
  `,
  styles: `
    .demo-badge {
      position: fixed;
      left: 50%;
      bottom: max(12px, env(safe-area-inset-bottom));
      z-index: 40;
      transform: translateX(-50%);
      display: inline-flex;
      align-items: center;
      gap: 6px;
      margin: 0;
      padding: 5px 12px;
      border: 1px solid var(--border);
      border-radius: 999px;
      background: color-mix(in srgb, var(--surface) 88%, transparent);
      backdrop-filter: blur(8px);
      box-shadow: var(--shadow);
      color: var(--muted);
      font-size: 11.5px;
      line-height: 1.2;
      letter-spacing: 0.01em;
      white-space: nowrap;
      pointer-events: none;
      user-select: none;
    }
    strong {
      color: var(--text);
      font-weight: 600;
    }
    .dot {
      width: 6px;
      height: 6px;
      border-radius: 50%;
      background: var(--warning);
    }
    @media (max-width: 520px) {
      .sep,
      .sep + span {
        display: none;
      }
    }
    @media print {
      .demo-badge {
        display: none;
      }
    }
  `,
})
export class DemoBadge {
  readonly visible = demoEnvironment;
}
