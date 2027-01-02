import {
  Component,
  ElementRef,
  Injector,
  ViewEncapsulation,
  afterNextRender,
  computed,
  inject,
  signal,
  viewChild,
} from '@angular/core';
import { ActivatedRoute } from '@angular/router';
import { FormsModule } from '@angular/forms';
import { Api, errorMessage } from '../../core/http/api';
import { AuthService } from '../../core/auth/auth';
import { Permission, permissions } from '../../core/auth/permissions';
import { EmptyState, Skeleton } from '../../shared/components/feedback/feedback';
import { NavIcon } from '../../shared/components/icon/icon';
import { ToastService } from '../../shared/services/toast.service';
import { DgAlert } from '../../shared/ui/alert';
import { BadgeTone, DgBadge } from '../../shared/ui/badge';
import { DgButton } from '../../shared/ui/button';
import { DgControl, DgField } from '../../shared/ui/forms/field';
import { DgModal } from '../../shared/ui/modal';
import { DgPagination } from '../../shared/ui/pagination';
import { operationIssue } from './account-errors';
import { AccountBody, AccountForm, BranchOption } from './account-form';
import { LucideBriefcaseBusiness, LucideUserRoundPlus } from './account-icons';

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
const labels = {
  'codigo-activacion': 'Generar código de activación',
  'restablecer-acceso': 'Restablecer acceso',
  baja: 'Dar de baja definitivamente',
  suspender: 'Suspender cuenta',
  reactivar: 'Reactivar cuenta',
  'revocar-sesiones': 'Revocar sesiones',
};
type Action = keyof typeof labels;
// Lo que ocurre al confirmar cada operación y cómo se comunica el resultado.
const effects: Record<Action, { detail: string; done: string; danger?: boolean }> = {
  'codigo-activacion': {
    detail: 'Se generará un código nuevo y los códigos anteriores dejarán de funcionar.',
    done: 'Código de activación generado',
  },
  'restablecer-acceso': {
    detail:
      'Se generará un código para elegir una contraseña nueva. Los códigos anteriores dejarán de funcionar.',
    done: 'Código de restablecimiento generado',
  },
  baja: {
    detail: 'Perderá el acceso de forma definitiva. Esta operación no se puede deshacer.',
    done: 'Empleado dado de baja',
    danger: true,
  },
  suspender: {
    detail:
      'Se cerrarán sus sesiones y no podrá entrar hasta que reactives la cuenta. Sus códigos dejarán de funcionar.',
    done: 'Cuenta suspendida',
    danger: true,
  },
  reactivar: {
    detail:
      'La cuenta volverá a estar disponible. Si nunca se activó, necesitará un código de activación nuevo.',
    done: 'Cuenta reactivada',
  },
  'revocar-sesiones': {
    detail:
      'Se cerrarán las sesiones abiertas en todos sus dispositivos. Podrá volver a entrar con su contraseña.',
    done: 'Sesiones revocadas',
  },
};
type Mode = 'detail' | 'edit' | 'new' | 'confirm' | 'code';

@Component({
  imports: [
    FormsModule,
    NavIcon,
    Skeleton,
    EmptyState,
    DgAlert,
    DgBadge,
    DgButton,
    DgControl,
    DgField,
    DgModal,
    DgPagination,
    AccountForm,
  ],
  templateUrl: './staff.html',
  // La biblioteca visual se carga con este módulo diferido y no pesa en el arranque.
  styleUrls: ['../../../styles/design-system.css', './staff.css'],
  encapsulation: ViewEncapsulation.None,
})
export class StaffPage {
  private readonly injector = inject(Injector);
  private readonly toast = inject(ToastService);
  private readonly api = inject(Api);
  readonly auth = inject(AuthService);
  readonly employee = inject(ActivatedRoute).snapshot.routeConfig?.path === 'employees';
  readonly path = this.employee ? '/empleados' : '/administradores';
  readonly noun = this.employee ? 'empleado' : 'administrador';
  readonly permissions = permissions;
  readonly states = {
    ACTIVO: 'Activo',
    PENDIENTE_ACTIVACION: 'Pendiente de activación',
    SUSPENDIDO: 'Suspendido',
    BAJA: 'Baja definitiva',
  };
  readonly tones: Record<Account['estado'], BadgeTone> = {
    ACTIVO: 'positive',
    PENDIENTE_ACTIVACION: 'warning',
    SUSPENDIDO: 'negative',
    BAJA: 'neutral',
  };
  readonly stateKeys = (Object.keys(this.states) as Account['estado'][]).filter(
    (key) => this.employee || key !== 'BAJA',
  );
  readonly actions = labels;
  readonly effects = effects;
  readonly workIcon = LucideBriefcaseBusiness;

  readonly rows = signal<Account[]>([]);
  readonly total = signal(0);
  readonly loading = signal(false);
  readonly error = signal('');
  offset = 0;
  search = '';
  state = '';
  branch = inject(ActivatedRoute).snapshot.queryParamMap.get('sucursal') ?? '';
  readonly branches = signal<BranchOption[]>([]);
  readonly branchState = signal<'loading' | 'ready' | 'error'>('loading');

  readonly mode = signal<Mode>('detail');
  readonly shown = signal(false);
  readonly busy = signal(false);
  readonly issue = signal('');
  readonly status = signal('');
  readonly copied = signal(false);
  readonly registered = signal(false);
  readonly selected = signal<Account | null>(null);
  readonly detailState = signal<'loading' | 'ready' | 'error'>('ready');
  readonly detailError = signal('');
  readonly code = signal<PersonalCode | null>(null);
  readonly action = signal<Action | null>(null);
  readonly modal = viewChild.required(DgModal);
  readonly form = viewChild(AccountForm);
  readonly codeText = viewChild<ElementRef<HTMLElement>>('codeText');
  private request = 0;
  private opening = 0;
  private target: Account | null = null;

  readonly view = computed(() => {
    const action = this.action();
    switch (this.mode()) {
      case 'new':
        return {
          heading: 'Registrar ' + this.noun,
          description: this.employee
            ? 'Crea una cuenta de acceso para tu equipo.'
            : 'Crea una cuenta con acceso a la administración.',
          icon: LucideUserRoundPlus,
        };
      case 'edit':
        return {
          heading: 'Editar ' + this.noun,
          description: 'Actualiza los datos de ' + this.fullName() + '.',
          icon: 'user',
        };
      case 'code':
        return {
          heading: 'Código de entrega personal',
          description: 'Compártelo solo con ' + this.fullName() + '.',
          icon: 'shield',
        };
      case 'confirm':
        return {
          heading: action ? labels[action] : '',
          description: 'Revisa el efecto antes de confirmar.',
          icon: action && effects[action].danger ? 'warning' : 'shield',
        };
      default:
        return {
          heading: 'Detalles de la cuenta',
          description: 'Consulta los datos y administra el acceso.',
          icon: 'user',
        };
    }
  });

  ngOnInit() {
    void this.load();
    if (this.employee) void this.loadBranches();
  }
  async loadBranches() {
    this.branchState.set('loading');
    try {
      const result = await this.api.get<{ sucursales: BranchOption[] }>('/sucursales', {
        solo_activos: true,
      });
      this.branches.set(result.sucursales);
      this.branchState.set('ready');
    } catch {
      this.branchState.set('error');
    }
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
  get filtered() {
    return !!(this.search.trim() || this.state || this.branch);
  }
  clearFilters() {
    this.search = this.state = this.branch = '';
    void this.load();
  }

  fullName() {
    const account = this.selected();
    return account ? account.nombre + ' ' + account.apellido : '';
  }
  initials(a: Account) {
    return ((a.nombre.trim()[0] ?? '') + (a.apellido.trim()[0] ?? '')).toUpperCase();
  }
  branchName(id: number | null) {
    return this.branches().find((branch) => branch.id === id)?.nombre ?? '#' + id;
  }
  private url(a: Account) {
    return this.path + '/' + (this.employee ? a.empleado_id : a.usuario_id);
  }

  start() {
    this.mode.set('new');
    this.open();
  }
  private open() {
    this.shown.set(true);
    afterNextRender(() => this.modal().open(), { injector: this.injector });
  }
  /** Cambia el contenido del diálogo y lleva el foco a la vista nueva. */
  private show(mode: Mode) {
    this.issue.set('');
    this.status.set('');
    this.copied.set(false);
    this.mode.set(mode);
    afterNextRender(
      () => {
        const panel = document.querySelector<HTMLElement>('.dg-modal[open]');
        const body = panel?.querySelector<HTMLElement>('.dg-body');
        if (body) body.scrollTop = 0;
        const first =
          mode === 'edit' ? panel?.querySelector<HTMLElement>('[dgControl]:not(:disabled)') : null;
        (first ?? panel?.querySelector<HTMLElement>('h2'))?.focus({ preventScroll: true });
      },
      { injector: this.injector },
    );
  }
  detail(a: Account) {
    this.target = a;
    this.mode.set('detail');
    this.open();
    void this.loadDetail();
  }
  async loadDetail() {
    const ticket = ++this.opening;
    const account = this.target;
    if (!account) return;
    this.detailState.set('loading');
    const priorToast = this.lastToast();
    try {
      const result = await this.api.get<Account>(this.url(account));
      if (ticket !== this.opening) return;
      this.selected.set(result);
      this.detailState.set('ready');
    } catch (e) {
      this.dismissNotice(priorToast, e);
      if (ticket !== this.opening) return;
      this.detailError.set(operationIssue(e));
      this.detailState.set('error');
    }
  }
  edit() {
    this.registered.set(false);
    this.show('edit');
  }
  back() {
    this.action.set(null);
    this.show('detail');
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
    this.registered.set(false);
    this.action.set(action);
    this.show('confirm');
  }

  readonly save = (body: AccountBody) => {
    const current = this.selected();
    return this.run(
      () =>
        current
          ? this.api.patch<Receipt>(this.url(current), body)
          : this.api.post<Receipt>(this.path, body),
      current ? 'Cambios guardados' : '',
    );
  };
  async perform() {
    const current = this.selected();
    const action = this.action();
    if (!current || !action || this.busy()) return;
    this.issue.set('');
    try {
      await this.run(
        () => this.api.post<Receipt>(this.url(current) + '/' + action, {}),
        effects[action].done,
      );
    } catch (e) {
      this.issue.set(operationIssue(e));
    }
  }
  private async run(send: () => Promise<Receipt>, done: string) {
    const priorToast = this.lastToast();
    const action = this.action();
    this.busy.set(true);
    try {
      const receipt = await send();
      this.selected.set(receipt);
      this.detailState.set('ready');
      this.code.set(receipt.activacion ?? receipt.restablecimiento ?? null);
      this.action.set(null);
      this.registered.set(!done);
      this.show(this.code() ? 'code' : 'detail');
      this.status.set(done);
      if (action === 'revocar-sesiones' && receipt.usuario_id === this.auth.user()?.id) {
        this.auth.endSession();
        return;
      }
      void this.load(this.offset);
    } catch (e) {
      this.dismissNotice(priorToast, e);
      throw e;
    } finally {
      this.busy.set(false);
    }
  }
  private lastToast() {
    return this.toast.items().at(-1)?.id ?? 0;
  }
  /** El interceptor también avisa. El diálogo ya explica el error y el duplicado sobra. */
  private dismissNotice(prior: number, error: unknown) {
    const notice = this.toast
      .items()
      .find(
        (item) =>
          item.id > prior &&
          item.title === 'Solicitud no completada' &&
          item.description === errorMessage(error),
      );
    if (notice) this.toast.dismiss(notice.id);
  }

  /** El diálogo terminó de cerrarse. */
  clear() {
    ++this.opening;
    this.target = null;
    this.shown.set(false);
    this.mode.set('detail');
    this.detailState.set('ready');
    this.registered.set(false);
    this.selected.set(null);
    this.action.set(null);
    this.code.set(null);
    this.issue.set('');
    this.status.set('');
    this.copied.set(false);
  }
  async copy() {
    this.issue.set('');
    try {
      await navigator.clipboard.writeText(this.code()!.codigo);
      this.copied.set(true);
    } catch {
      this.copied.set(false);
      const element = this.codeText()?.nativeElement;
      if (element) getSelection()?.selectAllChildren(element);
      this.issue.set('Selecciona el código y cópialo manualmente.');
    }
  }
  expires(raw: string) {
    return new Date(raw).toLocaleString('es-MX', {
      dateStyle: 'long',
      timeStyle: 'short',
      hourCycle: 'h23',
    });
  }
}
