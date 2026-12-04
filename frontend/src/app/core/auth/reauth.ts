import { Component, ElementRef, effect, inject, signal, viewChild } from '@angular/core';
import { AuthService } from './auth';
import { errorMessage } from '../http/api';

@Component({
  selector: 'dg-reauth',
  template: `<dialog
    #dialog
    class="account-dialog"
    aria-labelledby="reauth-title"
    (cancel)="cancel()"
  >
    <h2 id="reauth-title">Confirma tu identidad</h2>
    <p>
      Esta operación requiere un inicio de sesión reciente. Después de confirmar tu identidad,
      vuelve a enviar la operación.
    </p>
    <form class="form-stack" (submit)="$event.preventDefault(); verify(pass)">
      <label
        >Contraseña de tu cuenta<input
          #pass
          type="password"
          autofocus
          required
          autocomplete="current-password"
          maxlength="128"
      /></label>
      @if (error()) {
        <p role="alert">{{ error() }}</p>
      }
      <button class="btn btn-primary" [disabled]="busy()">Confirmar identidad</button>
      <button class="btn" type="button" (click)="cancel()" [disabled]="busy()">Cancelar</button>
    </form>
  </dialog>`,
})
export class ReauthDialog {
  auth = inject(AuthService);
  dialog = viewChild.required<ElementRef<HTMLDialogElement>>('dialog');
  busy = signal(false);
  error = signal('');
  constructor() {
    effect(() => {
      const el = this.dialog().nativeElement;
      if (this.auth.challenge() && this.auth.user()) {
        if (!el.open) el.showModal();
      } else {
        el.close();
        el.querySelector('form')?.reset();
        this.error.set('');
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
    } finally {
      input.value = '';
      this.busy.set(false);
    }
  }
}
