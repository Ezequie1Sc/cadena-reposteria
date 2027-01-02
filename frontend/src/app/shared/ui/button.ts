import { Component, booleanAttribute, input } from '@angular/core';

@Component({
  selector: 'button[dgButton]',
  host: {
    class: 'dg-button',
    '[attr.data-tone]': 'tone()',
    '[attr.aria-busy]': 'busy()',
    '[disabled]': 'busy()||disabled()',
  },
  template: `@if (busy()) {
      <span class="dg-spin" aria-hidden="true"></span>
    }
    <ng-content />`,
})
export class DgButton {
  readonly tone = input<'' | 'primary' | 'secondary' | 'danger'>('primary', { alias: 'dgButton' });
  readonly disabled = input(false, { transform: booleanAttribute });
  readonly busy = input(false, { transform: booleanAttribute });
}
