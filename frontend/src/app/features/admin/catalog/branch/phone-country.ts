import { Component, ElementRef, computed, inject, input, signal, viewChild } from '@angular/core';
import { NavIcon } from '../../../../shared/components/icon/icon';
import { Country, PhoneInput, countries } from './phone-input';

const plain = (text: string) => text.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();

/** Selector de país integrado en el campo de teléfono. */
@Component({
  selector: 'dg-phone-country',
  imports: [NavIcon],
  templateUrl: './phone-country.html',
  styleUrl: './phone-country.css',
  host: { '(focusout)': 'leave($event)' },
})
export class PhoneCountry {
  readonly phone = input.required<PhoneInput>();
  readonly open = signal(false);
  readonly query = signal('');
  readonly active = signal(0);
  readonly matches = computed(() => {
    const text = plain(this.query().trim());
    if (!text) return countries;
    const code = text.replace(/^(\+|00)/, '');
    return countries.filter(({ id, name, prefix }) =>
      /^\d+$/.test(code)
        ? prefix.slice(1).startsWith(code)
        : plain(name).includes(text) || id.toLowerCase() === text,
    );
  });
  private readonly host = inject<ElementRef<HTMLElement>>(ElementRef).nativeElement;
  private readonly toggle = viewChild.required<ElementRef<HTMLButtonElement>>('toggle');

  flag = (id: string) => 'banderas/' + id + '.svg';

  show() {
    if (this.open()) return this.close();
    this.query.set('');
    this.active.set(Math.max(0, countries.indexOf(this.phone().country())));
    this.open.set(true);
    setTimeout(() => {
      this.host.querySelector<HTMLInputElement>('input')?.focus({ preventScroll: true });
      this.reveal();
    });
  }
  close(focus = true) {
    this.open.set(false);
    if (focus) this.toggle().nativeElement.focus({ preventScroll: true });
  }
  leave(event: FocusEvent) {
    if (!this.host.contains(event.relatedTarget as Node | null)) this.close(false);
  }
  search(text: string) {
    this.query.set(text);
    this.active.set(0);
    setTimeout(() => this.reveal());
  }
  pick(country: Country | undefined) {
    if (!country) return;
    this.phone().choose(country);
    this.open.set(false);
    this.host
      .closest('dg-field')
      ?.querySelector<HTMLInputElement>('[dgPhone]')
      ?.focus({ preventScroll: true });
  }
  key(event: KeyboardEvent) {
    const count = this.matches().length;
    const step = { ArrowDown: 1, ArrowUp: -1 }[event.key];
    if (event.key === 'Enter') this.pick(this.matches()[this.active()]);
    else if (event.key === 'Escape') {
      // Cierra la lista, no el formulario.
      event.stopPropagation();
      this.close();
    } else if (step && count) {
      this.active.update((index) => (index + step + count) % count);
      setTimeout(() => this.reveal());
    } else return;
    event.preventDefault();
  }
  private reveal() {
    this.host.querySelector('[aria-selected=true]')?.scrollIntoView({ block: 'nearest' });
  }
}
