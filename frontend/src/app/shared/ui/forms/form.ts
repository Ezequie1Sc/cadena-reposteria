import {
  Directive,
  ElementRef,
  Injector,
  afterNextRender,
  inject,
  input,
  signal,
  output,
} from '@angular/core';
import { FormGroupDirective, NgForm } from '@angular/forms';

@Directive({
  selector: 'form[dgForm]',
  exportAs: 'dgForm',
  host: { '(submit)': 'submit($event)', '[attr.aria-busy]': 'busy()' },
})
export class DgForm {
  readonly action = input.required<() => void | Promise<unknown>>({ alias: 'dgForm' });
  readonly failed = output<unknown>();
  readonly busy = signal(false);
  private readonly form =
    inject(FormGroupDirective, { optional: true, self: true }) ?? inject(NgForm, { self: true });
  private readonly element = inject<ElementRef<HTMLFormElement>>(ElementRef);
  private readonly injector = inject(Injector);
  async submit(event: Event) {
    event.preventDefault();
    if (this.busy()) return;
    const control = this.form.control;
    control.markAllAsTouched();
    if (!control.valid) {
      this.focusError();
      return;
    }
    this.busy.set(true);
    try {
      await this.action()();
    } catch (error) {
      this.failed.emit(error);
    } finally {
      this.busy.set(false);
      if (control.invalid) this.focusError();
    }
  }
  focusError() {
    afterNextRender(
      () => {
        const first = this.element.nativeElement.querySelector<HTMLElement>(
          '[dgControl][aria-invalid="true"]:not(:disabled),[dgControl].ng-pending:not(:disabled)',
        );
        first?.focus({ preventScroll: true });
        first?.scrollIntoView({ block: 'center', behavior: 'instant' });
      },
      { injector: this.injector },
    );
  }
}
