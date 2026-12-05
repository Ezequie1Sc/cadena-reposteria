
import { computed, inject, Injectable, signal } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { Router } from '@angular/router';
import { firstValueFrom } from 'rxjs';
import { ToastService } from '../../shared/services/toast.service';
import { API_BASE } from '../config/api-config';
import { Permission } from './permissions';

export interface SessionProfile {
  id: number;
  rol_id: number;
  permisos: Permission[];
  nombre: string;
  apellido: string;
  email: string | null;
  username: string | null;
  telefono: string | null;
  rol: string;
  estado: string;
  empleado_id: number | null;
  numero_empleado: string | null;
  puesto: string | null;
  activo: boolean;
  cliente_id: number | null;
  sucursal_id: number | null;
}

@Injectable({ providedIn: 'root' })
export class AuthService {
  private readonly toast = inject(ToastService);
  private readonly http = inject(HttpClient);
  private readonly base = inject(API_BASE);
  private readonly router = inject(Router);
  private readonly current = signal<SessionProfile | null>(null);

  readonly user = this.current.asReadonly();
  readonly isAdmin = computed(() => this.user()?.rol_id === 1);
  readonly notice = signal('');

  private accessToken: string | null = null;
  private expiryTimer?: ReturnType<typeof setTimeout>;
  private deadline = 0;

  get home(): string {
    if (!this.user()) {
      return '/login';
    }

    if (this.isAdmin()) {
      return '/admin/dashboard';
    }

    if (this.can('vender')) {
      return '/empleado/pos';
    }

    if (this.can('repartir')) {
      return '/empleado/deliveries';
    }

    if (this.can('operar_caja')) {
      return '/empleado/cash';
    }

    if (this.can('gestionar_pedidos')) {
      return '/empleado/orders';
    }

    return '/empleado/profile';
  }

  can(key: Permission) {
    return this.isAdmin() || this.user()?.permisos?.includes(key) === true;
  }

  token(): string | null {
    if (this.accessToken && this.deadline <= Date.now()) this.expire();
    return this.accessToken;
  }

  async login(identifier: string, password: string) {
    this.clear();
    this.notice.set('');

    const result = await firstValueFrom(
      this.http.post<{ access_token: string; token_type: string }>(
        this.base + '/auth/login',
        {
          identifier: identifier.trim(),
          password,
        },
      ),
    );

    try {
      const encoded = result.access_token
        .split('.')[1]
        .replace(/-/g, '+')
        .replace(/_/g, '/');

      const exp: unknown = JSON.parse(atob(encoded)).exp;

      if (
        result.token_type !== 'bearer' ||
        typeof exp !== 'number' ||
        !Number.isFinite(exp) ||
        exp * 1000 <= Date.now()
      ) {
        throw new Error();
      }

      this.accessToken = result.access_token;
      this.deadline = exp * 1000;
      this.scheduleExpiration();
    } catch {
      this.clear();
      throw new Error('El servidor devolvió una sesión inválida o vencida.');
    }

    try {
      const user = await firstValueFrom(
        this.http.get<SessionProfile>(this.base + '/auth/me'),
      );

      if (!user.activo || ![1, 2].includes(user.rol_id)) {
        throw new Error(
          'El acceso a este portal está reservado a empleados y administradores activos.',
        );
      }

      if (this.token() !== result.access_token) {
        throw new Error('La sesión venció. Vuelve a ingresar.');
      }

      this.current.set(user);
    } catch (error) {
      this.clear();
      throw error;
    }
  }

  readonly challenge = signal(false);

  async renew(password: string) {
    const user = this.user();
    const token = this.token();

    if (!user || !token) {
      throw Error('Inicia sesión nuevamente.');
    }

    const result = await firstValueFrom(
      this.http.post<{
        access_token: string;
        perfil: SessionProfile;
        token_type: string;
      }>(this.base + '/auth/login', {
        identifier: user.username || user.email,
        password,
      }),
    );

    if (
      this.token() !== token ||
      result.perfil?.id !== user.id ||
      result.perfil.rol_id !== user.rol_id ||
      result.token_type !== 'bearer'
    ) {
      throw Error('La sesión cambió. Inicia sesión nuevamente.');
    }

    const exp = JSON.parse(
      atob(
        result.access_token
          .split('.')[1]
          .replace(/-/g, '+')
          .replace(/_/g, '/'),
      ),
    ).exp;

    if (!Number.isFinite(exp) || exp * 1000 <= Date.now()) {
      throw Error('Sesión vencida.');
    }

    this.accessToken = result.access_token;
    this.deadline = exp * 1000;

    clearTimeout(this.expiryTimer);
    this.scheduleExpiration();
    this.current.set(result.perfil);
  }

  private scheduleExpiration() {
    const remaining = this.deadline - Date.now();

    if (remaining <= 0) return this.expire();

    this.expiryTimer = setTimeout(
      () => this.scheduleExpiration(),
      Math.min(remaining, 2147483647),
    );
  }

  expire() {
    this.clear();

    this.toast.show(
      'info',
      'Sesión finalizada',
      'Ingresa de nuevo para continuar.',
    );

    this.notice.set('Tu sesión venció. Ingresa de nuevo para continuar.');

    void this.router.navigateByUrl('/login', {
      replaceUrl: true,
    });
  }

  async updateProfile(body: {
    nombre: string;
    apellido: string;
    telefono: string | null;
  }) {
    const token = this.token();

    const updated = await firstValueFrom(
      this.http.patch<SessionProfile>(this.base + '/auth/me', body),
    );

    if (!token || token !== this.token() || updated.id !== this.user()?.id) {
      throw new Error('La sesión cambió mientras se actualizaba el perfil.');
    }

    this.current.set(updated);
  }

  async logout() {
    const request = firstValueFrom(
      this.http.post<void>(this.base + '/auth/logout', {}),
    );

    this.endSession();

    try {
      await request;
    } catch {
      this.notice.set(
        'Saliste de este dispositivo. El servidor no confirmó la revocación.',
      );
    }
  }

  endSession() {
    this.clear();
    this.notice.set('');

    void this.router.navigateByUrl('/login', {
      replaceUrl: true,
    });
  }

  private clear() {
    this.challenge.set(false);
    this.toast.clear();

    clearTimeout(this.expiryTimer);

    this.accessToken = null;
    this.deadline = 0;
    this.current.set(null);
  }
}
