import { NavIcon } from '../icon/icon';
import { ChangeDetectionStrategy, Component, ElementRef, effect, inject, viewChild } from '@angular/core';
import { DialogService } from '../../services/dialog';
import { AuthService } from '../../../core/auth/auth';

@Component({
  imports: [NavIcon],
  selector: 'app-confirm-dialog',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <dialog
      #modal
      aria-labelledby="confirm-title"
      aria-describedby="confirm-detail"
      (cancel)="onCancel($event)"
    >
      @if (service.current(); as item) {
        <div class="dialog-content">
          <div class="dialog-mark" [class.danger]="item.danger" aria-hidden="true">
            <dg-icon [name]="item.danger ? 'warning' : 'shield'" [size]="20" />
          </div>
          <h2 id="confirm-title">{{ item.title }}</h2>
          <p id="confirm-detail">{{ item.description }}</p>
          @if (service.error()) {
            <p role="alert" class="dialog-error">{{ service.error() }}</p>
          }
          <div class="dialog-actions">
            <button
              autofocus
              type="button"
              class="btn btn-secondary"
              [disabled]="service.busy()"
              (click)="service.cancel()"
            >
              Cancelar
            </button>
            <button
              type="button"
              class="btn"
              [class.btn-primary]="!item.danger"
              [class.btn-danger]="item.danger"
              [attr.aria-busy]="service.busy()"
              [disabled]="service.busy()"
              (click)="service.confirm()"
            >
              {{ service.busy() ? 'Procesando…' : item.confirmLabel }}
            </button>
          </div>
        </div>
      }
    </dialog>
  `,
  styles: [
    `
      dialog {
        border: 1px solid var(--border);
        border-radius: var(--radius-xl);
        color: var(--text);
        box-shadow: var(--shadow-lg);
        background: var(--surface);
        padding: 0;
        margin: auto;
        width: min(460px, calc(100vw - 32px));
        max-height: 90dvh;
      }
      dialog::backdrop {
        background: rgb(24 20 18 / 55%);
        backdrop-filter: blur(3px);
      }
      .dialog-content {
        padding: 26px;
      }
      .dialog-mark {
        display: grid;
        place-items: center;
        background: var(--soft-accent);
        border: 1px solid var(--border);
        border-radius: var(--radius);
        width: 40px;
        height: 40px;
        color: var(--accent);
      }
      .dialog-mark.danger {
        background: var(--negative-soft);
        border-color: color-mix(in srgb, var(--negative) 28%, var(--border));
        color: var(--negative);
      }
      h2 {
        font-size: 1.25rem;
        letter-spacing: -0.03em;
        margin: 16px 0 6px;
      }
      p {
        color: var(--muted);
        white-space: pre-line;
        line-height: 1.55;
        font-size: 0.9rem;
        margin: 0;
      }
      .dialog-actions {
        display: flex;
        justify-content: flex-end;
        gap: 10px;
        margin-top: 22px;
      }
      .dialog-error {
        color: var(--negative);
        background: var(--negative-soft);
        border: 1px solid color-mix(in srgb, var(--negative) 28%, var(--border));
        padding: 10px 12px;
        border-radius: var(--radius-sm);
        margin-top: 14px;
        font-size: 0.84rem;
      }
    `,
  ],
})
export class ConfirmDialog {
  readonly service = inject(DialogService);
  private readonly auth = inject(AuthService);
  private readonly modal = viewChild<ElementRef<HTMLDialogElement>>('modal');

  constructor() {
    effect(() => {
      const dialog = this.modal()?.nativeElement;
      if (!dialog) return;
      if (this.service.current() && this.auth.user()) {
        if (!dialog.open) dialog.showModal();
      } else {
        if (dialog.open) dialog.close();
        if (!this.auth.user() && this.service.current()) this.service.reset();
      }
    });
  }

  onCancel(event: Event) {
    event.preventDefault();
    this.service.cancel();
  }
}
