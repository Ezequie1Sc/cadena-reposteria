import { ChangeDetectionStrategy, Component, inject, signal } from '@angular/core';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { ReactiveFormsModule, FormBuilder, Validators } from '@angular/forms';
import { Api, errorMessage } from '../../core/http/api';
import { NavIcon } from '../../shared/components/icon/icon';

@Component({
  imports: [ReactiveFormsModule, RouterLink, NavIcon],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `<main class="access-shell">
    <section class="panel access-card" aria-labelledby="access-heading">
      <div class="brand-lockup">
        <img src="/dulcegestion-identidad/dulcegestion-logo.svg" width="150" height="34" alt="DulceGestión" />
      </div>
      <h1 id="access-heading">{{ title }}</h1>
      @if (done()) {
        <p class="notice" role="status">
          {{ reset ? 'Contraseña restablecida.' : 'Cuenta activada.' }} Ya puedes iniciar sesión.
        </p>
      } @else {
        <p class="muted">Utiliza el código que te entregó tu administrador.</p>
        <form [formGroup]="form" (ngSubmit)="submit()" class="form-stack" novalidate>
          <label class="field">
            <span>{{ reset ? 'Usuario o correo electrónico' : 'Nombre de usuario' }}</span>
            <input
              formControlName="identifier"
              autocomplete="username"
              autocapitalize="none"
              spellcheck="false"
              required
              maxlength="254"
            />
          </label>
          <label class="field">
            <span>Código de {{ reset ? 'restablecimiento' : 'activación' }}</span>
            <input
              formControlName="codigo"
              autocomplete="off"
              spellcheck="false"
              required
              maxlength="39"
              aria-describedby="format"
            />
            <small id="format">Ocho grupos de cuatro caracteres, separados por guiones.</small>
          </label>
          <label class="field">
            <span>Nueva contraseña</span>
            <div class="access-secret">
              <input
                formControlName="password"
                [type]="showPassword() ? 'text' : 'password'"
                autocomplete="new-password"
                required
                minlength="15"
                maxlength="128"
              />
              <button
                type="button"
                class="shell-icon-button"
                [attr.aria-label]="showPassword() ? 'Ocultar contraseña' : 'Mostrar contraseña'"
                [attr.aria-pressed]="showPassword()"
                (click)="showPassword.set(!showPassword())"
              >
                <dg-icon [name]="showPassword() ? 'eye-off' : 'eye'" [size]="16" />
              </button>
            </div>
            <small>Usa entre 15 y 128 caracteres y evita contraseñas comunes.</small>
          </label>
          <label class="field">
            <span>Confirmar contraseña</span>
            <input
              formControlName="confirm"
              [type]="showPassword() ? 'text' : 'password'"
              autocomplete="new-password"
              required
            />
          </label>
          @if (error()) {
            <p class="alert-error" role="alert">{{ error() }}</p>
          }
          <button type="submit" class="btn btn-primary" [disabled]="busy()" [attr.aria-busy]="busy()">
            {{ busy() ? 'Guardando…' : title }}
          </button>
        </form>
      }
      <a routerLink="/login">Volver a iniciar sesión</a>
    </section>
  </main>`,
  styles: [
    `
      .access-secret {
        display: flex;
        align-items: center;
        gap: 8px;
      }
      .access-secret input {
        flex: 1;
        min-width: 0;
      }
    `,
  ],
})
export class AccessPage {
  private readonly api = inject(Api);
  readonly reset = inject(ActivatedRoute).snapshot.routeConfig?.path === 'restablecer';
  readonly title = this.reset ? 'Restablecer contraseña' : 'Activar mi cuenta';
  readonly busy = signal(false);
  readonly done = signal(false);
  readonly error = signal('');
  readonly showPassword = signal(false);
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
