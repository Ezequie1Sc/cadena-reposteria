import { Component, ElementRef, input, output, viewChild } from '@angular/core';
import type { LucideIconData } from '@lucide/angular';
import { NavIcon } from '../components/icon/icon';

export const dialogWidths = { sm: 460, md: 600, lg: 800, xl: 920, wide: 1080 } as const;
export type DialogSize = keyof typeof dialogWidths;
let sequence = 0;

@Component({
  selector: 'dg-modal',
  imports: [NavIcon],
  template: `<dialog
    #panel
    class="dg-modal"
    [style.--dg-width]="sizes[size()] + 'px'"
    [attr.aria-labelledby]="id"
    [attr.aria-describedby]="description() ? id + '-description' : null"
    (cancel)="$event.preventDefault(); close()"
    (close)="closed.emit()"
  >
    <div class="dg-frame">
      <header>
        <span class="dg-mark"><dg-icon [name]="icon()" [size]="22" /></span>
        <div>
          <h2 [id]="id" tabindex="-1">{{ heading() }}</h2>
          @if (description()) {
            <p [id]="id + '-description'">{{ description() }}</p>
          }
        </div>
        <button
          class="dg-reveal"
          type="button"
          aria-label="Cerrar"
          [disabled]="busy()"
          (click)="close()"
        >
          <dg-icon name="close" />
        </button>
      </header>
      <div class="dg-body" tabindex="0" role="region" [attr.aria-label]="heading()">
        <ng-content />
      </div>
      <footer><ng-content select="[dgActions]" /></footer>
    </div>
  </dialog>`,
})
export class DgModal {
  readonly id = 'dg-dialog-' + ++sequence;
  readonly sizes = dialogWidths;
  readonly size = input<DialogSize>('lg');
  readonly heading = input.required<string>();
  readonly description = input('');
  readonly icon = input<string | LucideIconData>('staff');
  readonly busy = input(false);
  readonly closed = output<void>();
  private readonly panel = viewChild.required<ElementRef<HTMLDialogElement>>('panel');
  private closing = false;
  open() {
    const panel = this.panel().nativeElement;
    if (panel.open) return;
    panel.showModal();
    const body = panel.querySelector<HTMLElement>('.dg-body')!;
    body.scrollTop = 0;
    const target =
      panel.querySelector<HTMLElement>('[autofocus]:not(:disabled)') ??
      body.querySelector<HTMLElement>('[dgControl]:not(:disabled)') ??
      panel.querySelector('h2');
    target?.focus({ preventScroll: true });
  }
  async close() {
    const panel = this.panel().nativeElement;
    if (!panel.open || this.closing || this.busy()) return;
    this.closing = true;
    panel.classList.add('dg-leave');
    await Promise.allSettled(panel.getAnimations().map((animation) => animation.finished));
    panel.classList.remove('dg-leave');
    if (!this.busy()) panel.close();
    this.closing = false;
  }
}
