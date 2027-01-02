import { Component, ElementRef, effect, inject, signal, viewChild } from '@angular/core';
import { AuthService } from './auth';
import { errorMessage } from '../http/api';
import { NavIcon } from '../../shared/components/icon/icon';

@Component({
  selector: 'dg-reauth',
  imports: [NavIcon],
  template: `<dialog
    #dialog
    class="account-dialog"
    aria-labelledby="reauth-title"
    aria-describedby="reauth-text"
    (cancel)="busy() ? $event.preventDefault() : cancel()"
  >
    <dg-icon name="shield" [size]="22" />
    <h2 id="reauth-title">Confirma tu identidad</h2>
    <p id="reauth-text">
      Esta operación requiere un inicio de sesión reciente. Después de confirmar tu identidad,
      vuelve a enviar la operación.
    </p>
    <form class="form-stack" (submit)="$event.preventDefault(); verify(pass)">
      <label for="reauth-pass">Contraseña de tu cuenta</label>
      <div>
        <input
          #pass
          id="reauth-pass"
          [type]="shown() ? 'text' : 'password'"
          autofocus
          required
          autocomplete="current-password"
          maxlength="128"
          [attr.aria-invalid]="!!error()"
          aria-describedby="reauth-error"
          (input)="error.set('')"
        />
        <button
          type="button"
          [attr.aria-label]="shown() ? 'Ocultar' : 'Mostrar'"
          (click)="shown.set(!shown())"
        >
          <dg-icon [name]="shown() ? 'eye-off' : 'eye'" />
        </button>
      </div>
      <p id="reauth-error" role="alert">{{ error() }}</p>
      <footer>
        <button class="btn" type="button" (click)="cancel()" [disabled]="busy()">Cancelar</button>
        <button class="btn btn-primary" [attr.aria-busy]="busy()" [disabled]="busy()">
          Confirmar identidad
        </button>
      </footer>
    </form>
  </dialog>`,
  styles: `
    dialog {
      border-radius: 20px;
    }
    dialog > dg-icon {
      padding: 11px;
      color: var(--accent);
      background: var(--soft-accent);
      border-radius: 14px;
    }
    h2 {
      margin: 14px 0 6px;
      font-size: 1.3rem;
    }
    p {
      margin: 0 0 18px;
      font-size: 0.875rem;
      color: var(--muted);
    }
    form {
      gap: 7px;
    }
    div {
      position: relative;
    }
    input {
      width: 100%;
      min-height: 46px;
      padding-right: 50px;
    }
    input[aria-invalid='true'] {
      border-color: var(--negative);
    }
    div button {
      position: absolute;
      inset: 1px 1px 1px auto;
      width: 44px;
      color: var(--muted);
    }
    #reauth-error {
      margin: 0;
      color: var(--negative);
    }
    footer {
      display: flex;
      flex-wrap: wrap;
      gap: 10px;
      margin-top: 12px;
    }
    footer button {
      flex: 1 1 150px;
      min-height: 46px;
    }
  `,
})
export class ReauthDialog {
  auth = inject(AuthService);
  dialog = viewChild.required<ElementRef<HTMLDialogElement>>('dialog');
  busy = signal(false);
  error = signal('');
  shown = signal(false);
  constructor() {
    effect(() => {
      const el = this.dialog().nativeElement;
      if (this.auth.challenge() && this.auth.user()) {
        if (!el.open) el.showModal();
      } else {
        el.close();
        el.querySelector('form')?.reset();
        this.error.set('');
        this.shown.set(false);
      }
    });
  }
  cancel() {
    this.auth.challenge.set(false);
  }
  async verify(input: HTMLInputElement) {
    if (this.busy()) return;
    this.busy.set(true);
    try {
      await this.auth.renew(input.value);
      this.cancel();
    } catch (e) {
      this.error.set(errorMessage(e));
      input.focus();
    } finally {
      input.value = '';
      this.busy.set(false);
    }
  }
}
