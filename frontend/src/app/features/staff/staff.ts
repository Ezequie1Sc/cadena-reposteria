import { Component, ElementRef, ViewChild, inject, signal } from '@angular/core';
import { ActivatedRoute } from '@angular/router';
import { FormsModule } from '@angular/forms';
import { Api, errorMessage } from '../../core/http/api';
import { AuthService } from '../../core/auth/auth';
import { NavIcon } from '../../shared/components/icon/icon';

import { keys, Permission, permissions } from '../../core/auth/permissions';
export interface Account {
  usuario_id: number;
  empleado_id: number | null;
  username: string | null;
  nombre: string;
  apellido: string;
  estado: 'ACTIVO' | 'PENDIENTE_ACTIVACION' | 'SUSPENDIDO' | 'BAJA';
  permisos: Permission[];
  numero_empleado: string | null;
  email: string | null;
  telefono: string | null;
  puesto: string | null;
  sucursal_id: number | null;
}
interface PersonalCode {
  codigo: string;
  expira_en: string;
}
interface Receipt extends Account {
  activacion?: PersonalCode;
  restablecimiento?: PersonalCode;
}
const empty = () => ({
  permisos: [] as Permission[],
  nombre: '',
  apellido: '',
  username: '',
  email: '',
  telefono: '',
  puesto: '',
  sucursal_id: null as number | null,
});
const labels = {
  'codigo-activacion': 'Generar código de activación',
  'restablecer-acceso': 'Restablecer acceso',
  baja: 'Dar de baja definitivamente',
  suspender: 'Suspender cuenta',
  reactivar: 'Reactivar cuenta',
  'revocar-sesiones': 'Revocar sesiones',
};
type Action = keyof typeof labels;
@Component({ imports: [FormsModule, NavIcon], templateUrl: './staff.html' })
export class StaffPage {
  private api = inject(Api);
  readonly auth = inject(AuthService);
  readonly employee = inject(ActivatedRoute).snapshot.routeConfig?.path === 'employees';
  readonly path = this.employee ? '/empleados' : '/administradores';
  readonly title = this.employee ? 'Empleados' : 'Administradores';
  readonly keys = keys;
  readonly permissions = permissions;
  toggle(p: Permission) {
    this.draft.permisos = this.draft.permisos.includes(p)
      ? this.draft.permisos.filter((k) => k !== p)
      : [...this.draft.permisos, p];
  }
  readonly states = {
    BAJA: 'Baja definitiva',
    ACTIVO: 'Activo',
    PENDIENTE_ACTIVACION: 'Pendiente de activación',
    SUSPENDIDO: 'Suspendido',
  };
  readonly actions = labels;
  rows = signal<Account[]>([]);
  total = signal(0);
  offset = 0;
  search = '';
  state = '';
  branch = inject(ActivatedRoute).snapshot.queryParamMap.get('sucursal') ?? '';
  branches = signal<{ id: number; nombre: string }[]>([]);
  busy = signal(false);
  loading = signal(false);
  error = signal('');
  issue = signal('');
  status = signal('');
  selected = signal<Account | null>(null);
  code = signal<PersonalCode | null>(null);
  action: Action | null = null;
  mode = signal<'detail' | 'edit' | 'new' | 'confirm' | 'code'>('detail');
  draft = empty();
  private request = 0;
  @ViewChild('dialog', { static: true }) dialog!: ElementRef<HTMLDialogElement>;
  ngOnInit() {
    void this.load();
    if (this.employee)
      void this.api
        .get<{ sucursales: { id: number; nombre: string }[] }>('/sucursales', {
          solo_activos: true,
        })
        .then((r) => this.branches.set(r.sucursales))
        .catch((e) => this.error.set(errorMessage(e)));
  }
  async load(offset = 0) {
    const ticket = ++this.request;
    this.offset = offset;
    this.loading.set(true);
    this.error.set('');
    try {
      const result = await this.api.get<{ total: number; items: Account[] }>(this.path, {
        limit: 20,
        offset,
        busqueda: this.search.trim(),
        estado: this.state,
        sucursal_id: this.employee ? this.branch : null,
      });
      if (ticket === this.request) {
        this.rows.set(result.items);
        this.total.set(result.total);
      }
    } catch (e) {
      if (ticket === this.request) this.error.set(errorMessage(e));
    } finally {
      if (ticket === this.request) this.loading.set(false);
    }
  }
  private url(a: Account) {
    return this.path + '/' + (this.employee ? a.empleado_id : a.usuario_id);
  }
  start() {
    this.selected.set(null);
    this.draft = empty();
    this.mode.set('new');
    this.show();
  }
  private show() {
    this.issue.set('');
    this.status.set('');
    this.dialog.nativeElement.showModal();
  }
  async detail(a: Account) {
    if (this.busy()) return;
    this.busy.set(true);
    try {
      this.selected.set(await this.api.get<Account>(this.url(a)));
      this.mode.set('detail');
      this.show();
    } catch (e) {
      this.error.set(errorMessage(e));
    } finally {
      this.busy.set(false);
    }
  }
  edit(a: Account) {
    this.draft = {
      permisos: [...(a.permisos ?? [])],
      nombre: a.nombre,
      apellido: a.apellido,
      username: a.username ?? '',
      email: a.email ?? '',
      telefono: a.telefono ?? '',
      puesto: a.puesto ?? '',
      sucursal_id: a.sucursal_id,
    };
    this.issue.set('');
    this.mode.set('edit');
  }
  available(a: Account): Action[] {
    const own = this.auth.user()?.id === a.usuario_id;
    if (a.estado === 'BAJA') return [];
    if (a.estado === 'PENDIENTE_ACTIVACION')
      return this.employee ? ['codigo-activacion', 'suspender', 'baja'] : ['codigo-activacion'];
    if (a.estado === 'SUSPENDIDO') return this.employee ? ['reactivar', 'baja'] : ['reactivar'];
    return own
      ? ['revocar-sesiones']
      : [
          'restablecer-acceso',
          'revocar-sesiones',
          'suspender',
          ...(this.employee ? ['baja' as const] : []),
        ];
  }
  confirm(action: Action) {
    this.action = action;
    this.issue.set('');
    this.mode.set('confirm');
  }
  async save() {
    if (this.busy()) return;
    this.busy.set(true);
    this.issue.set('');
    const current = this.selected(),
      d = this.draft;
    try {
      let r: Receipt;
      if (this.mode() === 'confirm' && current && this.action) {
        r = await this.api.post<Receipt>(this.url(current) + '/' + this.action, {});
      } else {
        const body = {
          nombre: d.nombre.trim(),
          apellido: d.apellido.trim(),
          email: d.email.trim() || null,
          telefono: d.telefono.trim() || null,
          ...(this.employee
            ? { permisos: d.permisos, puesto: d.puesto.trim(), sucursal_id: d.sucursal_id }
            : {}),
        };
        r = current
          ? await this.api.patch<Receipt>(this.url(current), body)
          : await this.api.post<Receipt>(this.path, { ...body, username: d.username.trim() });
      }
      this.selected.set(r);
      this.code.set(r.activacion ?? r.restablecimiento ?? null);
      this.mode.set(this.code() ? 'code' : 'detail');
      this.status.set('Operación confirmada.');
      if (this.action === 'revocar-sesiones' && r.usuario_id === this.auth.user()?.id) {
        this.auth.endSession();
        return;
      }
      this.action = null;
      await this.load(this.offset);
    } catch (e) {
      this.issue.set(errorMessage(e));
    } finally {
      this.busy.set(false);
    }
  }
  close() {
    if (!this.busy()) this.dialog.nativeElement.close();
  }
  clear() {
    this.selected.set(null);
    this.action = null;
    this.code.set(null);
    this.issue.set('');
    this.status.set('');
    this.draft = empty();
  }
  async copy() {
    try {
      await navigator.clipboard.writeText(this.code()!.codigo);
      this.status.set('Código copiado.');
    } catch {
      this.issue.set('Selecciona el código y cópialo manualmente.');
    }
  }
  expires(raw: string) {
    return new Date(raw).toLocaleString('es-MX');
  }
}
