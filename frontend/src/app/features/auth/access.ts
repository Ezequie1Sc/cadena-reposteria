import { Component, inject, signal } from '@angular/core';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { ReactiveFormsModule, FormBuilder, Validators } from '@angular/forms';
import { Api, errorMessage } from '../../core/http/api';

@Component({
  imports: [ReactiveFormsModule, RouterLink],
  template: `<main class="access-shell">
    <section class="panel access-card">
      <div class="brand-lockup"><img src="brand.svg" width="34" alt="" />DulceGestión</div>
      <h1>{{ title }}</h1>
      @if (done()) {
        <p role="status">
          {{ reset ? 'Contraseña restablecida.' : 'Cuenta activada.' }} Ya puedes iniciar sesión.
        </p>
      } @else {
        <p class="muted">Utiliza el código que te entregó tu administrador.</p>
        <form [formGroup]="form" (ngSubmit)="submit()" class="form-stack">
          <label
            >{{ reset ? 'Usuario o correo electrónico' : 'Nombre de usuario'
            }}<input formControlName="identifier" autocomplete="username" required maxlength="254"
          /></label>
          <label
            >Código de {{ reset ? 'restablecimiento' : 'activación'
            }}<input
              formControlName="codigo"
              autocomplete="off"
              spellcheck="false"
              required
              maxlength="39"
              aria-describedby="format"
          /></label>
          <small id="format">Ocho grupos de cuatro caracteres, separados por guiones.</small>
          <label
            >Nueva contraseña<input
              formControlName="password"
              type="password"
              autocomplete="new-password"
              required
              minlength="15"
              maxlength="128"
          /></label>
          <small>Usa entre 15 y 128 caracteres y evita contraseñas comunes.</small>
          <label
            >Confirmar contraseña<input
              formControlName="confirm"
              type="password"
              autocomplete="new-password"
              required
          /></label>
          @if (error()) {
            <p role="alert">{{ error() }}</p>
          }
          <button class="btn btn-primary" [disabled]="busy()">
            {{ busy() ? 'Guardando…' : title }}
          </button>
        </form>
      }
      <a routerLink="/login">Volver a iniciar sesión</a>
    </section>
  </main>`,
})
export class AccessPage {
  private api = inject(Api);
  readonly reset = inject(ActivatedRoute).snapshot.routeConfig?.path === 'restablecer';
  readonly title = this.reset ? 'Restablecer contraseña' : 'Activar mi cuenta';
  readonly busy = signal(false);
  readonly done = signal(false);
  readonly error = signal('');
  readonly form = inject(FormBuilder).nonNullable.group({
    identifier: ['', Validators.required],
    codigo: ['', Validators.pattern(/^(?:[a-f0-9]{4}-){7}[a-f0-9]{4}$/i)],
    password: ['', [Validators.minLength(15), Validators.maxLength(128)]],
    confirm: ['', Validators.required],
  });
  async submit() {
    if (this.busy()) return;
    const { identifier, codigo, password, confirm } = this.form.getRawValue();
    if (this.form.invalid || !codigo || !password || password !== confirm) {
      this.error.set('Revisa el formato del código y confirma que las contraseñas coincidan.');
      return;
    }
    this.busy.set(true);
    this.error.set('');
    try {
      await this.api.post('/auth/' + (this.reset ? 'restablecer-contrasena' : 'activar-cuenta'), {
        identifier: identifier.trim(),
        codigo: codigo.toUpperCase(),
        password,
      });
      this.form.reset();
      this.done.set(true);
    } catch (e) {
      this.error.set(errorMessage(e));
    } finally {
      this.busy.set(false);
    }
  }
}
