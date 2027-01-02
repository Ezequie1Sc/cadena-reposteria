import {
  Component,
  ElementRef,
  Injector,
  ViewEncapsulation,
  afterNextRender,
  computed,
  inject,
  input,
  output,
  signal,
} from '@angular/core';
import {
  AbstractControl,
  FormControl,
  FormGroup,
  ReactiveFormsModule,
  ValidatorFn,
  Validators,
} from '@angular/forms';
import { keys, permissions, Permission } from '../../core/auth/permissions';
import { Skeleton } from '../../shared/components/feedback/feedback';
import { NavIcon } from '../../shared/components/icon/icon';
import { DgAlert } from '../../shared/ui/alert';
import { DgControl, DgField } from '../../shared/ui/forms/field';
import { DgForm } from '../../shared/ui/forms/form';
import { accountIssues, AccountField } from './account-errors';
import {
  LucideAtSign,
  LucideBriefcaseBusiness,
  LucideMail,
  LucidePhone,
  LucideTruck,
  LucideWallet,
} from './account-icons';
import type { Account } from './staff';

export interface BranchOption {
  id: number;
  nombre: string;
}
export interface AccountBody {
  nombre: string;
  apellido: string;
  email: string | null;
  telefono: string | null;
  permisos?: Permission[];
  puesto?: string;
  sucursal_id?: number | null;
  username?: string;
}

// Cada comprobación devuelve el texto que explica qué corregir.
const check =
  (explain: (value: string) => string): ValidatorFn =>
  ({ value }: AbstractControl<string>) => {
    const issue = value ? explain(value) : '';
    return issue ? { issue } : null;
  };
const limit = (max: number) => (value: string) =>
  value.length > max ? `Usa como máximo ${max} caracteres. Ahora tiene ${value.length}.` : '';
const filled = (missing: string) =>
  check((value) => (value.trim() ? limit(100)(value) : missing + ' No uses solo espacios.'));
const email: ValidatorFn = (control) => {
  if (!Validators.email(control)) return null;
  const value: string = control.value.trim();
  const [name, domain] = value.split('@');
  return {
    issue: /\s/.test(value)
      ? 'El correo no puede llevar espacios.'
      : !value.includes('@')
        ? 'Falta la arroba. Escríbelo como nombre@correo.com.'
        : !name
          ? 'Falta el nombre antes de la arroba, por ejemplo nombre@correo.com.'
          : !domain
            ? 'Falta el dominio después de la arroba, por ejemplo @correo.com.'
            : 'Ingresa un correo electrónico válido, por ejemplo nombre@correo.com.',
  };
};
const phone = check((value) => {
  const missing = 10 - value.trim().length;
  return missing > 0
    ? `El teléfono necesita al menos 10 caracteres. ${missing === 1 ? 'Falta 1' : 'Faltan ' + missing}.`
    : limit(20)(value);
});
const username = check((value) => {
  const wrong = [...new Set(value.match(/[^a-zA-Z0-9._-]/gu))];
  if (wrong.includes(' ')) return 'El nombre de usuario no puede llevar espacios.';
  if (wrong.length)
    return `Quita «${wrong.join(' ')}». Usa letras sin acento, números, puntos, guiones o guiones bajos.`;
  return value.length < 3
    ? `Usa al menos 3 caracteres. Ahora tiene ${value.length}.`
    : limit(50)(value);
});

const personal = {
  title: 'Información personal',
  icon: 'user',
  fields: [
    {
      name: 'nombre',
      label: 'Nombre',
      placeholder: 'Ej. María',
      icon: 'user',
      type: 'text',
      max: 100,
      missing: 'Ingresa el nombre.',
    },
    {
      name: 'apellido',
      label: 'Apellido',
      placeholder: 'Ej. García',
      icon: 'user',
      type: 'text',
      max: 100,
      missing: 'Ingresa el apellido.',
    },
    {
      name: 'email',
      label: 'Correo electrónico',
      placeholder: 'Ej. maria@correo.com',
      icon: LucideMail,
      type: 'email',
      max: null,
      missing: '',
    },
    {
      name: 'telefono',
      label: 'Teléfono',
      placeholder: 'Ej. 999 000 0000',
      icon: LucidePhone,
      type: 'tel',
      max: 20,
      missing: '',
    },
  ],
} as const;
const access = {
  name: 'username',
  label: 'Nombre de usuario',
  placeholder: 'Ej. maria.garcia',
  icon: LucideAtSign,
  type: 'text',
  max: null,
  missing: 'Ingresa el nombre de usuario.',
} as const;
const position = {
  name: 'puesto',
  label: 'Puesto',
  placeholder: 'Ej. Cajero',
  icon: LucideBriefcaseBusiness,
  type: 'text',
  max: 100,
  missing: 'Ingresa el puesto.',
} as const;

const text = () => new FormControl('', { nonNullable: true });
const option = () => new FormControl(false, { nonNullable: true });

/** Formulario único para crear y editar empleados y administradores. */
@Component({
  selector: 'dg-account-form',
  imports: [ReactiveFormsModule, Skeleton, NavIcon, DgAlert, DgControl, DgField, DgForm],
  templateUrl: './account-form.html',
  styleUrl: './account-form.css',
  encapsulation: ViewEncapsulation.None,
})
export class AccountForm {
  readonly employee = input.required<boolean>();
  /** La cuenta que se edita. Sin ella, el formulario registra una nueva. */
  readonly account = input<Account | null>(null);
  readonly branches = input<BranchOption[]>([]);
  readonly branchState = input<'loading' | 'ready' | 'error'>('ready');
  readonly save = input.required<(body: AccountBody) => Promise<void>>();
  readonly reloadBranches = output<void>();

  readonly groups = computed(() =>
    this.employee()
      ? [
          personal,
          {
            title: 'Información laboral',
            icon: LucideBriefcaseBusiness,
            fields: [access, position],
          },
        ]
      : [personal, { title: 'Acceso al sistema', icon: LucideAtSign, fields: [access] }],
  );
  /** Conserva visible la sucursal asignada aunque ya no esté habilitada. */
  readonly options = computed(() => {
    const assigned = this.account()?.sucursal_id;
    const branches = this.branches();
    return assigned == null || branches.some((branch) => branch.id === assigned)
      ? branches
      : [{ id: assigned, nombre: `Sucursal #${assigned} (no habilitada)` }, ...branches];
  });
  readonly keys = keys;
  readonly permissions = permissions;
  readonly cards = {
    vender: { icon: 'bag', description: 'Registrar ventas' },
    operar_caja: { icon: LucideWallet, description: 'Realizar operaciones de caja' },
    gestionar_pedidos: { icon: 'orders', description: 'Administrar pedidos' },
    repartir: { icon: LucideTruck, description: 'Gestionar entregas' },
  };
  readonly explain = { issue: (data: unknown) => String(data) };
  readonly notice = signal('');
  readonly form = new FormGroup({
    nombre: text(),
    apellido: text(),
    email: text(),
    telefono: text(),
    username: text(),
    puesto: text(),
    sucursal_id: new FormControl<number | null>(null),
    permisos: new FormGroup({
      vender: option(),
      operar_caja: option(),
      gestionar_pedidos: option(),
      repartir: option(),
    } satisfies Record<Permission, FormControl<boolean>>),
  });
  private readonly host = inject<ElementRef<HTMLElement>>(ElementRef);
  private readonly injector = inject(Injector);

  get selected() {
    return keys.filter((key) => this.form.controls.permisos.controls[key].value);
  }

  ngOnInit() {
    const { nombre, apellido, telefono, puesto, sucursal_id } = this.form.controls;
    nombre.setValidators([Validators.required, filled('Ingresa el nombre.')]);
    apellido.setValidators([Validators.required, filled('Ingresa el apellido.')]);
    this.form.controls.email.setValidators(email);
    telefono.setValidators(phone);
    if (!this.account())
      this.form.controls.username.setValidators([Validators.required, username]);
    if (this.employee()) {
      puesto.setValidators([Validators.required, filled('Ingresa el puesto.')]);
      sucursal_id.setValidators(Validators.required);
    }
    const account = this.account();
    this.form.reset({
      nombre: account?.nombre ?? '',
      apellido: account?.apellido ?? '',
      email: account?.email ?? '',
      telefono: account?.telefono ?? '',
      username: account?.username ?? '',
      puesto: account?.puesto ?? '',
      sucursal_id: account?.sucursal_id ?? null,
      permisos: Object.fromEntries(
        keys.map((key) => [key, !!account?.permisos?.includes(key)]),
      ) as Record<Permission, boolean>,
    });
  }

  readonly send = async () => {
    const value = this.form.getRawValue();
    const body: AccountBody = {
      nombre: value.nombre.trim(),
      apellido: value.apellido.trim(),
      email: value.email.trim() || null,
      telefono: value.telefono.trim() || null,
      ...(this.employee()
        ? {
            permisos: this.selected,
            puesto: value.puesto.trim(),
            sucursal_id: value.sucursal_id,
          }
        : {}),
      ...(this.account() ? {} : { username: value.username.trim() }),
    };
    this.notice.set('');
    this.form.disable();
    try {
      await this.save()(body);
    } finally {
      this.form.enable();
    }
  };

  /** Un rechazo anterior del servidor no impide volver a enviar. */
  retry() {
    for (const control of Object.values(this.form.controls))
      if (control.hasError('server')) control.updateValueAndValidity();
  }

  fail(error: unknown) {
    const { general = '', ...issues } = accountIssues(error, {
      employee: this.employee(),
      editing: !!this.account(),
    });
    for (const [name, server] of Object.entries(issues)) {
      const control = this.form.controls[name as AccountField];
      control.setErrors({ ...control.errors, server });
      control.markAsTouched();
    }
    this.notice.set(general);
    afterNextRender(
      () => {
        // DgForm enfoca los campos. Aquí se atienden el aviso general y los permisos.
        const host = this.host.nativeElement;
        if (host.querySelector('[dgControl][aria-invalid="true"]')) return;
        const target = host.querySelector<HTMLElement>('[data-issue]');
        target?.focus({ preventScroll: true });
        target?.scrollIntoView({ block: 'center' });
      },
      { injector: this.injector },
    );
  }
}
