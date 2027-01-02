import {
  Component,
  ElementRef,
  Injector,
  ViewEncapsulation,
  afterNextRender,
  computed,
  effect,
  inject,
  signal,
  untracked,
  viewChild,
} from '@angular/core';
import { posIcons } from '../../shared/components/icon/pos-icons';
import { FormsModule } from '@angular/forms';
import { StorePage, Shift, Named } from './common';
import { reportZone } from '../../core/config/api-config';
import { AnimatedNumber } from '../../shared/charts/animated-number';
import { EmptyState, Skeleton } from '../../shared/components/feedback/feedback';
import { NavIcon } from '../../shared/components/icon/icon';
import { DgAlert } from '../../shared/ui/alert';
import { DgBadge, type BadgeTone } from '../../shared/ui/badge';
import { DgButton } from '../../shared/ui/button';
import { DgControl, DgField } from '../../shared/ui/forms/field';
import { DgForm } from '../../shared/ui/forms/form';
import { DgModal } from '../../shared/ui/modal';
import { DgPagination } from '../../shared/ui/pagination';

interface Move {
  id: number;
  tipo: string;
  importe: string;
  motivo: string | null;
  fecha?: string;
}

interface Totals {
  cobros: number;
  ventas_netas: string;
  ventas_brutas: string;
  devoluciones: string;
}

interface Close {
  esperado: string;
  contado: string;
  diferencia: string;
}

interface PendingMove {
  key: string;
  body: {
    tipo: string;
    importe: string;
    motivo: string;
  };
}

type CashAction = 'open' | 'create' | 'move' | 'close';
type CashModal = 'income' | 'withdrawal' | 'close' | null;
type CashTab = 'movements' | 'history';

@Component({
  imports: [
    FormsModule,
    AnimatedNumber,
    EmptyState,
    Skeleton,
    NavIcon,
    DgAlert,
    DgBadge,
    DgButton,
    DgControl,
    DgField,
    DgForm,
    DgModal,
    DgPagination,
  ],
  templateUrl: './cash.html',
  styleUrls: [
    '../../../styles/design-system.css',
    '../admin/catalog/catalog.css',
    '../commerce/commerce.css',
    './cash.css',
  ],
  encapsulation: ViewEncapsulation.None,
})
export class Cash extends StorePage {
  readonly boxes = signal<(Named & { sucursal_id: number })[]>([]);
  readonly branches = signal<Named[]>([]);
  readonly shifts = signal<Shift[]>([]);

  readonly active = signal<Shift | null>(null);
  readonly selected = signal<Shift | null>(null);

  readonly expected = signal<string | null>(null);
  readonly closed = signal<Close | null>(null);
  readonly summary = signal<Totals | null>(null);
  readonly moves = signal<Move[]>([]);

  readonly tab = signal<CashTab>('movements');
  readonly modal = signal<CashModal>(null);
  readonly pendingMove = signal<PendingMove | null>(null);

  boxId: number | null = null;
  branch: number | null = null;

  boxName = '';
  fund = '';
  count = '';
  reason = '';
  amount = '';
  type = 'INGRESO';

  offset = 0;
  numeric(v: string | number | null | undefined): number { return Number(v) || 0; }
  boxOffset = 0;
  moveOffset = 0;

  // ========================================
  // PRESENTACIÓN
  // ========================================

  readonly icons = posIcons;
  readonly moneyPattern = '[0-9]{1,13}([.][0-9]{1,2})?';
  readonly positivePattern = '(?!0+([.]0+)?$)' + this.moneyPattern;
  readonly moneyIssues = {
    required: 'Escribe el importe. Usa 0.00 si no hay efectivo.',
    pattern: 'Usa solo números y punto decimal, por ejemplo 1250.50.',
  };
  readonly movementIssues = {
    required: 'Escribe el importe del movimiento.',
    pattern: 'Usa un importe mayor que cero, por ejemplo 250.00.',
  };
  readonly reasonIssues = {
    required: 'Describe el motivo del movimiento.',
    pattern: 'Describe el motivo con al menos 3 caracteres.',
  };
  readonly boxIssues = {
    required: 'Escribe el nombre de la caja.',
    pattern: 'Escribe el nombre de la caja.',
  };
  /** La primera carga terminó correctamente. */
  readonly loaded = signal(false);
  /** Últimos importes del turno: evitan el parpadeo mientras se actualizan. */
  private readonly kept = signal<{ id: number; expected: string | null; totals: Totals } | null>(null);
  private readonly recent = computed(() => {
    const kept = this.kept();
    return this.busy() && kept?.id === this.selected()?.id ? kept : null;
  });
  readonly balance = computed(() => this.expected() ?? this.recent()?.expected ?? null);
  readonly totals = computed(() => this.summary() ?? this.recent()?.totals ?? null);
  private readonly dialog = viewChild(DgModal);
  private readonly shiftTitle = viewChild<ElementRef<HTMLElement>>('shiftTitle');
  private readonly injector = inject(Injector);
  private opener: HTMLElement | null = null;

  readonly create = async () => this.act('create');
  readonly openShift = async () => this.act('open');
  readonly move = async () => this.act('move');
  readonly closeShift = async () => this.act('close');

  constructor() {
    super();
    effect(() => this.dialog()?.open());
    effect(() => {
      const totals = this.summary();
      const shift = this.selected();
      if (totals && shift) this.kept.set({ id: shift.id, expected: this.expected(), totals });
    });
    // Al terminar una operación, el foco vuelve al control que la abrió.
    effect(() => {
      if (this.modal() || this.busy()) return;
      const opener = untracked(() => this.opener);
      if (!opener) return;
      this.opener = null;
      afterNextRender(
        () =>
          (opener.isConnected && !opener.matches(':disabled')
            ? opener
            : this.shiftTitle()?.nativeElement
          )?.focus(),
        { injector: this.injector },
      );
    });
  }

  private show$(kind: CashModal) {
    this.opener = document.activeElement as HTMLElement | null;
    this.modal.set(kind);
  }

  when(date: string | null | undefined): string {
    return date
      ? new Date(date).toLocaleString('es-MX', {
          dateStyle: 'medium',
          timeStyle: 'short',
          timeZone: reportZone,
        })
      : '';
  }

  dismiss() {
    void this.dialog()?.close();
  }

  showingMoves(): boolean {
    return this.tab() === 'movements' && !!this.selected();
  }

  branchLabel(id: number): string {
    return this.branches().find((b) => b.id === id)?.nombre ?? 'Sucursal ' + id;
  }

  /** Diferencia del corte de un turno cerrado, a partir de los importes registrados. */
  cutOf(s: Shift): string | null {
    if (s.estado === 'ABIERTA' || s.contado === null || s.esperado_cierre === null) return null;
    return (
      (Math.round(Number(s.contado) * 100) - Math.round(Number(s.esperado_cierre) * 100)) /
      100
    ).toFixed(2);
  }

  cutTone(difference: string | number): BadgeTone {
    const value = Number(difference);
    return value === 0 ? 'positive' : value < 0 ? 'negative' : 'warning';
  }

  cutLabel(difference: string | number): string {
    const value = Number(difference);
    return value === 0 ? 'Caja cuadrada' : value < 0 ? 'Faltante' : 'Sobrante';
  }

  async viewShift(s: Shift) {
    await this.showHistory(s);
    afterNextRender(
      () => {
        const title = this.shiftTitle()?.nativeElement;
        title?.focus({ preventScroll: true });
        title?.scrollIntoView({ block: 'center' });
      },
      { injector: this.injector },
    );
  }

  ngOnInit() {
    void this.start();
  }

  start() {
    return this.run(async () => {
      if (this.auth.isAdmin()) {
        const result = await this.api.get<{
          sucursales: Named[];
        }>('/sucursales');

        this.branches.set(result.sucursales);
      }

      await this.load();
      this.loaded.set(true);
    });
  }

  async load() {
    const previousBox = this.boxId;
    const previousShift = this.selected()?.id;

    const [boxes, shifts, active] = await Promise.all([
      this.api.get<(Named & { sucursal_id: number })[]>(
        '/pos/cajas',
        {
          limit: 20,
          offset: this.boxOffset,
        },
      ),

      this.api.get<Shift[]>('/pos/sesiones', {
        limit: 20,
        offset: this.offset,
      }),

      this.auth.isAdmin()
        ? null
        : this.api.get<Shift | null>('/pos/sesiones/activa'),
    ]);

    this.boxes.set(boxes);
    this.shifts.set(shifts);
    this.active.set(active);

    this.boxId = boxes.some((b) => b.id === previousBox)
      ? previousBox
      : boxes[0]?.id ?? null;

    const selected = this.auth.isAdmin()
      ? shifts.find((s) => s.id === previousShift) ?? null
      : active;

    await this.select(selected);
  }

  refresh() {
    return this.run(() => this.load());
  }

  show(s: Shift, n = 0) {
    return this.run(() => this.select(s, n));
  }

  showCurrent() {
    const current = this.active();

    if (current) {
      this.tab.set('movements');
      return this.show(current);
    }

    return this.refresh();
  }

  showHistory(s: Shift) {
    this.tab.set('movements');
    return this.show(s);
  }

  async select(s: Shift | null, offset = 0) {
    this.selected.set(s);
    this.summary.set(null);
    this.expected.set(null);
    this.moves.set([]);
    this.pendingMove.set(null);

    this.moveOffset = offset;

    if (!s) return;

    const raw = sessionStorage.getItem(this.moveKey(s.id));

    if (raw) {
      const op = JSON.parse(raw) as PendingMove;

      this.pendingMove.set(op);
      this.amount = op.body.importe;
      this.reason = op.body.motivo;
      this.type = op.body.tipo;
    }

    const url = '/pos/sesiones/' + s.id;

    const [balance, totals, moves] = await Promise.all([
      s.estado === 'ABIERTA'
        ? this.api.get<{ esperado: string }>(url + '/arqueo')
        : null,

      this.api.get<Totals>(url + '/resumen'),

      this.api.get<Move[]>(url + '/movimientos', {
        limit: 20,
        offset,
      }),
    ]);

    this.expected.set(balance?.esperado ?? null);
    this.summary.set(totals);
    this.moves.set(moves);
  }

  private moveKey(shiftId: number): string {
    return 'dg.move.' + this.auth.user()!.id + '.' + shiftId;
  }

  boxLabel(id: number): string {
    return this.boxes().find((b) => b.id === id)?.nombre
      ?? `Caja ${id}`;
  }

  isCurrent(): boolean {
    return this.selected()?.id === this.active()?.id
      && this.active() !== null;
  }

  canOperate(): boolean {
    const s = this.selected();

    if (!s || s.estado !== 'ABIERTA') return false;

    return this.auth.isAdmin() || this.isCurrent();
  }

  setFund(value: number) {
    this.fund = value.toFixed(2);
  }

  validMoney(value: string): boolean {
    return /^[0-9]+(\.[0-9]{1,2})?$/.test(value.trim())
      && Number.isFinite(Number(value))
      && Number.isSafeInteger(Math.round(Number(value) * 100))
      && Number(value) >= 0;
  }

  validMovement(): boolean {
    return this.validMoney(this.amount)
      && Number(this.amount) > 0
      && this.reason.trim().length >= 3
      && this.reason.trim().length <= 255;
  }

  difference(): number | null {
    const expected = this.expected();

    if (expected === null || !this.validMoney(this.count)) {
      return null;
    }

    return (
      Math.round(Number(this.count) * 100)
      - Math.round(Number(expected) * 100)
    ) / 100;
  }

  differenceLabel(): string {
    const difference = this.difference();

    if (difference === null) return 'Pendiente de conteo';
    if (difference === 0) return 'Caja cuadrada';

    return difference > 0
      ? 'Sobrante de efectivo'
      : 'Faltante de efectivo';
  }

  openMovement(kind: 'income' | 'withdrawal') {
    if (this.busy() || !this.canOperate()) return;

    if (kind === 'withdrawal' && !this.auth.isAdmin()) return;

    if (this.pendingMove()) {
      this.recoverMovement();
      return;
    }

    this.error.set('');
    this.notice.set('');

    this.amount = '';
    this.reason = '';
    this.type = kind === 'income' ? 'INGRESO' : 'RETIRO';

    this.show$(kind);
  }

  recoverMovement() {
    const pending = this.pendingMove();

    if (!pending || !this.canOperate()) return;

    if (
      pending.body.tipo === 'RETIRO'
      && !this.auth.isAdmin()
    ) return;

    this.amount = pending.body.importe;
    this.reason = pending.body.motivo;
    this.type = pending.body.tipo;

    this.show$(this.type === 'RETIRO' ? 'withdrawal' : 'income');
  }

  openClose() {
    if (
      this.busy()
      || !this.canOperate()
      || this.pendingMove()
      || this.expected() === null
    ) return;

    this.error.set('');
    this.notice.set('');
    this.count = '';
    this.show$('close');
  }

  closeModal() {
    if (this.busy()) return;

    this.modal.set(null);
  }

  moveLabel(type: string): string {
    switch (type) {
      case 'VENTA':
        return 'Venta en efectivo';

      case 'INGRESO':
        return 'Ingreso de efectivo';

      case 'RETIRO':
        return 'Retiro de efectivo';

      case 'DEVOLUCION':
        return 'Devolución';

      case 'APERTURA':
        return 'Fondo inicial';

      default:
        return type.replaceAll('_', ' ');
    }
  }

  isOutgoing(type: string): boolean {
    return ['RETIRO', 'DEVOLUCION', 'EGRESO'].includes(type);
  }

  act(kind: CashAction) {
    const s = this.selected();

    if (this.busy()) return;

    if (kind === 'create' && !this.auth.isAdmin()) return;

    if (kind === 'open') {
      if (
        this.auth.isAdmin()
        || this.active()
        || !this.boxId
        || !this.validMoney(this.fund)
      ) return;
    }

    if (kind === 'move' || kind === 'close') {
      if (!s || !this.canOperate()) return;
    }

    if (kind === 'move') {
      if (!this.validMovement()) return;

      if (
        this.type !== 'INGRESO'
        && this.type !== 'RETIRO'
      ) return;

      if (
        this.type === 'RETIRO'
        && !this.auth.isAdmin()
      ) return;
    }

    if (
      kind === 'close'
      && (
        this.pendingMove()
        || this.expected() === null
        || !this.validMoney(this.count)
      )
    ) return;

    const url = '/pos/sesiones/' + s?.id;

    const title = {
      open: 'Abrir turno',
      create: 'Registrar caja',
      move: 'Registrar movimiento',
      close: 'Cerrar turno',
    }[kind];

    const description = {
      open:
        this.boxLabel(this.boxId ?? 0)
        + '\nFondo inicial: '
        + this.peso(this.fund)
        + '\n\nComprueba que este efectivo esté en la caja.',
      create: this.boxName.trim() + '\n' + this.branchLabel(this.branch ?? 0),

      move:
        this.moveLabel(this.type)
        + ': '
        + this.peso(this.amount)
        + '\nMotivo: '
        + this.reason.trim(),

      close:
        'Efectivo esperado: '
        + this.peso(this.expected() ?? 0)
        + '\nEfectivo contado: '
        + this.peso(this.count)
        + '\n'
        + this.differenceLabel()
        + ': '
        + this.peso(this.difference() ?? 0)
        + '\n\nNecesitarás abrir otro turno para seguir vendiendo.',
    }[kind];

    return this.run(async () => {
      await this.dialogs.run(
        title,
        description,
        async () => {
          if (kind === 'open') {
            await this.api.post('/pos/sesiones', {
              caja_id: this.boxId,
              fondo: this.fund,
            });

            this.fund = '';
            this.closed.set(null);
          }

          if (kind === 'create') {
            await this.api.post('/pos/cajas', {
              sucursal_id: this.branch,
              nombre: this.boxName.trim(),
            });

            this.boxName = '';
          }

          if (kind === 'close') {
            const result = await this.api.post<Close>(
              url + '/cerrar',
              {
                contado: this.count,
              },
            );

            this.closed.set(result);
            this.count = '';
          }

          if (kind === 'move') {
            const body = {
              tipo: this.type,
              importe: this.amount,
              motivo: this.reason.trim(),
            };

            const key = this.moveKey(s!.id);
            const raw = sessionStorage.getItem(key);

            const op: PendingMove = raw
              ? JSON.parse(raw)
              : {
                  key: crypto.randomUUID(),
                  body,
                };

            if (
              JSON.stringify(op.body)
              !== JSON.stringify(body)
            ) {
              throw Error(
                'Concilia el movimiento pendiente antes de cambiar sus datos.',
              );
            }

            sessionStorage.setItem(key, JSON.stringify(op));
            this.pendingMove.set(op);

            try {
              await this.api.post(
                url + '/movimientos',
                body,
                op.key,
              );
            } catch (e) {
              const status = (e as { status: number }).status;

              if ([404, 409, 422].includes(status)) {
                sessionStorage.removeItem(key);
                this.pendingMove.set(null);
              }

              throw e;
            }

            sessionStorage.removeItem(key);
            this.pendingMove.set(null);

            this.amount = '';
            this.reason = '';
          }

          this.modal.set(null);

          this.notice.set(
            kind === 'open'
              ? 'Turno abierto correctamente.'
              : kind === 'close'
                ? 'Turno cerrado correctamente.'
                : kind === 'move'
                  ? 'Movimiento registrado correctamente.'
                  : 'Caja registrada correctamente.',
          );
        },
        kind === 'move' ? 'Confirmar movimiento' : title,
        kind === 'close',
      );

      await this.load();
    });
  }
}