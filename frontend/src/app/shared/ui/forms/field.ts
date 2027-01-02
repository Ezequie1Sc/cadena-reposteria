import {
  ChangeDetectionStrategy,
  ChangeDetectorRef,
  DestroyRef,
  Component,
  Directive,
  ElementRef,
  booleanAttribute,
  contentChild,
  forwardRef,
  inject,
  input,
  signal,
} from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { NgControl, Validators } from '@angular/forms';
import type { LucideIconData } from '@lucide/angular';
import { NavIcon } from '../../components/icon/icon';
import { FieldMessages, validationMessage } from './validation';

let sequence = 0;

@Directive({
  selector: 'input[dgControl],select[dgControl],textarea[dgControl]',
  host: {
    '[id]': 'field.controlId()',
    '[attr.aria-required]': "field.required ? 'true' : null",
    '[attr.aria-invalid]': "field.state==='invalid' ? 'true' : null",
    '[attr.aria-describedby]': 'field.descriptionId',
    '[attr.aria-busy]': "field.state==='pending' ? 'true' : null",
    '[attr.aria-readonly]': "field.readOnly() ? 'true' : null",
    '[attr.readonly]': "field.readOnly() ? '' : null",
    '(drop)': 'guard($event)',
    '(click)': 'guard($event)',
    '(mousedown)': 'guard($event)',
    '(keydown)': 'guard($event)',
  },
})
export class DgControl {
  readonly field: DgField = inject(forwardRef(() => DgField));
  readonly model = inject(NgControl, { self: true });
  readonly element =
    inject<ElementRef<HTMLInputElement | HTMLSelectElement | HTMLTextAreaElement>>(ElementRef)
      .nativeElement;
  private readonly cd = inject(ChangeDetectorRef);
  private readonly destroy = inject(DestroyRef);
  ngOnInit() {
    this.model.control?.events
      .pipe(takeUntilDestroyed(this.destroy))
      .subscribe(() => this.cd.markForCheck());
  }
  guard(event: Event) {
    if (
      !this.field.readOnly() ||
      !['select-one', 'select-multiple', 'checkbox', 'radio', 'file'].includes(this.element.type)
    )
      return;
    if (event instanceof KeyboardEvent && ['Tab', 'Escape'].includes(event.key)) return;
    event.preventDefault();
  }
}

@Component({
  selector: 'dg-field',
  changeDetection: ChangeDetectionStrategy.Eager,
  imports: [NavIcon],
  templateUrl: './field.html',
  host: {
    '[attr.data-state]': 'state',
    '[attr.data-kind]': 'kind()',
    '[class.dg-selected]': 'selected',
  },
})
export class DgField {
  readonly controlId = input('dg-field-' + ++sequence);
  readonly label = input.required<string>();
  readonly hint = input('');
  readonly icon = input<string | LucideIconData>('');
  readonly prefix = input('');
  readonly kind = input<'text' | 'password' | 'check' | 'switch' | 'card' | 'file'>('text');
  readonly readOnly = input(false, { transform: booleanAttribute });
  readonly messages = input<FieldMessages>({});
  readonly validHint = input('');
  /** required marca los obligatorios. optional escribe «(opcional)» en los demás. */
  readonly mark = input<'required' | 'optional' | 'none'>('required');
  readonly shown = signal(false);
  readonly child = contentChild(DgControl);
  get control() {
    return this.child()?.model.control;
  }
  get selected() {
    return this.choice && !!this.control?.value;
  }
  get choice() {
    return ['check', 'switch', 'card'].includes(this.kind());
  }
  get required() {
    return (
      this.control?.hasValidator(Validators.required) ||
      this.control?.hasValidator(Validators.requiredTrue) ||
      this.child()?.element.required
    );
  }
  get state(): string {
    const c = this.control;
    if (!c) return 'neutral';
    if (c.disabled) return 'disabled';
    if (this.readOnly()) return 'readonly';
    if (c.pending) return 'pending';
    if (!c.touched && !c.dirty) return 'neutral';
    if (c.invalid) return 'invalid';
    if (
      c.value == null ||
      c.value === '' ||
      c.value === false ||
      (Array.isArray(c.value) && !c.value.length)
    )
      return 'neutral';
    return 'valid';
  }
  get descriptionId() {
    return (
      [
        this.hint() ? this.controlId() + '-hint' : '',
        this.feedback ? this.controlId() + '-msg' : '',
      ]
        .filter(Boolean)
        .join(' ') || null
    );
  }
  get feedback() {
    switch (this.state) {
      case 'invalid':
        return validationMessage(this.control?.errors ?? null, this.messages());
      case 'pending':
        return 'Validando…';
      case 'valid':
        return this.validHint();
      default:
        return '';
    }
  }
  togglePassword() {
    const element = this.child()?.element;
    if (!(element instanceof HTMLInputElement)) return;
    this.shown.update((value) => !value);
    element.type = this.shown() ? 'text' : 'password';
  }
}
