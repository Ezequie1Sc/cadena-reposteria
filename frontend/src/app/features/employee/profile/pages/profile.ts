
import { Component, inject, signal, computed } from '@angular/core';
import {
  FormBuilder,
  ReactiveFormsModule,
  Validators,
} from '@angular/forms';

import { AuthService } from '../../../../core/auth/auth';
import { Api, errorMessage } from '../../../../core/http/api';

type ProfileTab = 'personal' | 'security';

@Component({
  imports: [ReactiveFormsModule],
  templateUrl: './profile.html',
  styleUrl: './profile.css',
})
export class ProfilePage {
  readonly auth = inject(AuthService);

  private readonly api = inject(Api);
  private readonly fb = inject(FormBuilder).nonNullable;

  readonly account = this.auth.user()!;

  // Navegación
  readonly activeTab = signal<ProfileTab>('personal');

  // Estados
  readonly busy = signal(false);
  readonly message = signal('');
  readonly error = signal('');

  // Visibilidad de contraseñas
  readonly showCurrent = signal(false);
  readonly showNew = signal(false);
  readonly showConfirm = signal(false);

  // Iniciales del usuario
  readonly initials = computed(() => {
    const user = this.auth.user();

    const first = user?.nombre?.trim().charAt(0) || '';
    const last = user?.apellido?.trim().charAt(0) || '';

    return (first + last).toUpperCase() || 'U';
  });

  // Información personal
  readonly details = this.fb.group({
    nombre: [
      this.account.nombre,
      [Validators.required, Validators.maxLength(100)],
    ],
    apellido: [
      this.account.apellido,
      [Validators.required, Validators.maxLength(100)],
    ],
    telefono: [
      this.account.telefono ?? '',
      Validators.maxLength(20),
    ],
  });

  // Cambio de contraseña
  readonly password = this.fb.group({
    actual: ['', Validators.required],
    nueva: [
      '',
      [
        Validators.required,
        Validators.minLength(15),
        Validators.maxLength(128),
      ],
    ],
    confirm: ['', Validators.required],
  });

  setTab(tab: ProfileTab): void {
    if (this.busy()) return;

    this.activeTab.set(tab);
    this.error.set('');
    this.message.set('');

    if (tab === 'personal') {
      this.resetPasswordVisibility();
    }
  }

  resetPasswordVisibility(): void {
    this.showCurrent.set(false);
    this.showNew.set(false);
    this.showConfirm.set(false);
  }

  resetDetails(): void {
    if (this.busy()) return;

    const user = this.auth.user();

    if (!user) return;

    this.details.reset({
      nombre: user.nombre,
      apellido: user.apellido,
      telefono: user.telefono ?? '',
    });

    this.error.set('');
    this.message.set('');
  }

  passwordLength(): number {
    return this.password.controls.nueva.value.length;
  }

  passwordStrength(): number {
    const value = this.password.controls.nueva.value;

    if (!value) return 0;
    if (value.length < 15) return 1;
    if (value.length > 128) return 1;

    let score = 2;

    if (
      value.length >= 20 ||
      (/[a-z]/.test(value) && /[A-Z]/.test(value))
    ) {
      score++;
    }

    if (/\d/.test(value) && /[^a-zA-Z0-9\s]/.test(value)) {
      score++;
    }

    return Math.min(score, 4);
  }

  passwordStrengthLabel(): string {
    switch (this.passwordStrength()) {
      case 1:
        return 'Longitud no válida';

      case 2:
        return 'Aceptable';

      case 3:
        return 'Buena';

      case 4:
        return 'Alta';

      default:
        return 'Sin contraseña';
    }
  }

  passwordsMatch(): boolean {
    const { nueva, confirm } = this.password.getRawValue();

    return !!confirm && nueva === confirm;
  }

  async save(change = false): Promise<void> {
    if (this.busy()) return;

    this.error.set('');
    this.message.set('');

    const form = change ? this.password : this.details;

    form.markAllAsTouched();

    if (form.invalid) {
      this.error.set(
        change
          ? 'Revisa los campos y los requisitos de la contraseña.'
          : 'Revisa los datos personales antes de continuar.',
      );

      return;
    }

    if (change) {
      const { nueva, confirm } = this.password.getRawValue();

      if (nueva !== confirm) {
        this.error.set('Las contraseñas no coinciden.');
        return;
      }
    } else {
      const { nombre, apellido } = this.details.getRawValue();

      if (!nombre.trim() || !apellido.trim()) {
        this.error.set('El nombre y el apellido son obligatorios.');
        return;
      }
    }

    this.busy.set(true);

    try {
      if (change) {
        const { actual, nueva } = this.password.getRawValue();

        await this.api.post('/auth/cambiar-contrasena', {
          password_actual: actual,
          password: nueva,
        });

        this.password.reset();
        this.resetPasswordVisibility();

        this.auth.endSession();

        this.auth.notice.set(
          'Contraseña actualizada. Inicia sesión nuevamente.',
        );
      } else {
        const { nombre, apellido, telefono } =
          this.details.getRawValue();

        await this.auth.updateProfile({
          nombre: nombre.trim(),
          apellido: apellido.trim(),
          telefono: telefono.trim() || null,
        });

        this.details.reset({
          nombre: nombre.trim(),
          apellido: apellido.trim(),
          telefono: telefono.trim(),
        });

        this.message.set(
          'Tu información personal se actualizó correctamente.',
        );
      }
    } catch (e) {
      this.error.set(errorMessage(e));
    } finally {
      this.busy.set(false);
    }
  }
}
