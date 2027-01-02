import { Directive, ElementRef, computed, forwardRef, inject, signal } from '@angular/core';
import {
  AbstractControl,
  ControlValueAccessor,
  NG_VALIDATORS,
  NG_VALUE_ACCESSOR,
  ValidationErrors,
  Validator,
} from '@angular/forms';
import {
  AsYouType,
  Metadata,
  getCountries,
  getCountryCallingCode,
  parsePhoneNumberFromString,
  type CountryCode,
  type NumberingPlan,
} from 'libphonenumber-js/min';

export interface Country {
  id: CountryCode;
  name: string;
  prefix: string;
}
const home: CountryCode = 'MX';
const names = new Intl.DisplayNames(['es-MX'], { type: 'region' });
/** México primero y los demás por orden alfabético. */
export const countries: readonly Country[] = getCountries()
  .map((id) => ({ id, name: names.of(id) ?? id, prefix: '+' + getCountryCallingCode(id) }))
  .sort((a, b) => +(b.id === home) - +(a.id === home) || a.name.localeCompare(b.name, 'es'));
/** País principal de los prefijos que comparten varios. */
const shared: Record<string, CountryCode> = {
  1: 'US',
  7: 'RU',
  39: 'IT',
  44: 'GB',
  47: 'NO',
  61: 'AU',
  212: 'MA',
  262: 'RE',
  358: 'FI',
  590: 'GP',
  599: 'CW',
};
const find = (id: CountryCode) => countries.find((country) => country.id === id)!;

const digitsOf = (text: string) => text.replace(/\D/g, '');
function plan(id: CountryCode) {
  const metadata = new Metadata();
  metadata.selectNumberingPlan(id);
  // La biblioteca publica nationalPrefix() pero no la declara en sus tipos.
  const numberingPlan = metadata.numberingPlan as
    (NumberingPlan & { nationalPrefix(): string | undefined }) | undefined;
  const lengths = numberingPlan!.possibleLengths();
  return {
    min: Math.min(...lengths),
    max: Math.max(...lengths),
    // Algunos países anteponen un dígito al marcar dentro del país. No se guarda.
    trunk: id === home ? '' : (numberingPlan!.nationalPrefix() ?? ''),
  };
}
const limit = (id: CountryCode, digits: string) => {
  const { max, trunk } = plan(id);
  return max + (trunk && digits.startsWith(trunk) ? trunk.length : 0);
};
/** México retiró en 2019 los prefijos 1, 01, 044 y 045, pero aún circulan números escritos así. */
const withoutOldPrefix = (id: CountryCode, digits: string) =>
  id === home ? digits.replace(/^(?:01|044|045|1)(?=\d{10}$)/, '') : digits;

/**
 * Muestra el número con el formato del país y entrega el valor en E.164 (+529991234567). Un teléfono
 * guardado que no se reconoce se muestra y se conserva tal como está mientras nadie lo cambie.
 */
@Directive({
  selector: 'input[dgPhone]',
  exportAs: 'dgPhone',
  providers: [
    { provide: NG_VALUE_ACCESSOR, useExisting: forwardRef(() => PhoneInput), multi: true },
    { provide: NG_VALIDATORS, useExisting: forwardRef(() => PhoneInput), multi: true },
  ],
  host: {
    type: 'tel',
    inputmode: 'tel',
    autocomplete: 'off',
    '(beforeinput)': 'guard($event)',
    '(input)': 'typed($event)',
    '(paste)': 'paste($event)',
    '(blur)': 'touched()',
  },
})
export class PhoneInput implements ControlValueAccessor, Validator {
  readonly country = signal<Country>(find(home));
  readonly disabled = signal(false);
  private readonly warning = signal('');
  readonly hint = computed(() => {
    const { id, name } = this.country();
    const { min, max } = plan(id);
    return this.warning() || `${name}: ${min === max ? max : `de ${min} a ${max}`} dígitos.`;
  });
  private readonly input = inject<ElementRef<HTMLInputElement>>(ElementRef).nativeElement;
  private digits = '';
  private saved = '';
  private changed: (value: string) => void = () => {};
  touched: () => void = () => {};

  registerOnChange(fn: (value: string) => void) {
    this.changed = fn;
  }
  registerOnTouched(fn: () => void) {
    this.touched = fn;
  }
  setDisabledState(disabled: boolean) {
    this.disabled.set(disabled);
    this.input.disabled = disabled;
  }
  writeValue(value: string | null) {
    this.saved = value ?? '';
    this.warning.set('');
    const number = parsePhoneNumberFromString(this.saved, home);
    if (number?.isValid()) {
      this.country.set(find(number.country ?? home));
      this.show(number.nationalNumber);
    } else {
      this.country.set(find(home));
      this.digits = digitsOf(this.saved);
      this.input.value = this.saved;
    }
  }

  choose(country: Country) {
    this.country.set(country);
    this.warning.set('');
    if (!this.digits) return;
    const extra = this.digits.length - limit(country.id, this.digits);
    if (extra > 0) this.warning.set(this.tooMany(country, this.digits.length));
    this.show(this.digits);
    this.emit();
  }

  /** Rechaza el dígito que sobra sin alterar los que ya están. */
  guard(event: InputEvent) {
    const text = event.data ?? '';
    if (event.inputType !== 'insertText' || !/\d/.test(text)) return;
    const { value, selectionStart, selectionEnd } = this.input;
    const next = digitsOf(
      value.slice(0, selectionStart ?? 0) + text + value.slice(selectionEnd ?? 0),
    );
    if (value.trim().startsWith('+') || next.length <= limit(this.country().id, next)) return;
    event.preventDefault();
  }

  typed(event: Event) {
    this.warning.set('');
    const { value } = this.input;
    if (/^\s*(\+|00)/.test(value)) return this.international(value);
    let caret = digitsOf(value.slice(0, this.input.selectionStart ?? value.length)).length;
    let digits = digitsOf(value);
    // Borrar un separador borra el dígito anterior. Si no, el formato lo volvería a poner.
    const type = (event as InputEvent).inputType;
    if (type === 'deleteContentBackward' && digits === this.digits && caret > 0) {
      digits = digits.slice(0, caret - 1) + digits.slice(caret);
      caret--;
    }
    this.show(digits.slice(0, limit(this.country().id, digits)), caret);
    this.emit();
  }

  paste(event: ClipboardEvent) {
    const text = event.clipboardData?.getData('text').trim() ?? '';
    const pasted = digitsOf(text);
    const foreign = /^(\+|00)/.test(text);
    // Un fragmento corto se inserta donde está el cursor.
    if (!foreign && pasted.length < 7 && pasted) {
      const { value, selectionStart, selectionEnd } = this.input;
      const next = digitsOf(
        value.slice(0, selectionStart ?? 0) + text + value.slice(selectionEnd ?? 0),
      );
      if (next.length <= limit(this.country().id, next)) return;
    }
    event.preventDefault();
    if (!pasted || this.disabled()) return;
    this.warning.set('');
    if (foreign) return this.international(text);
    const { id, prefix } = this.country();
    let digits = withoutOldPrefix(id, pasted);
    // Número con prefijo internacional, pero sin el signo.
    const code = prefix.slice(1);
    if (digits.length > limit(id, digits) && digits.startsWith(code))
      digits = withoutOldPrefix(id, digits.slice(code.length));
    // No se recorta: los dígitos que sobran podrían ser los correctos.
    if (digits.length > limit(id, digits)) {
      this.warning.set(this.tooMany(this.country(), digits.length));
      return;
    }
    this.show(digits);
    this.emit();
  }

  /** Mueve el prefijo escrito o pegado al selector de país. */
  private international(text: string) {
    const typed = new AsYouType();
    typed.input(text.trim().replace(/^00/, '+'));
    const code = typed.getCallingCode();
    if (!code) {
      this.digits = digitsOf(text);
      return this.changed(text.trim());
    }
    const prefix = '+' + code;
    const current = this.country();
    const country =
      countries.find(({ id }) => id === typed.getCountry()) ??
      (current.prefix === prefix ? current : undefined) ??
      // Al completar el número, la bandera se ajusta si otro país comparte el prefijo.
      countries.find(({ id }) => id === shared[code]) ??
      countries.find((item) => item.prefix === prefix) ??
      current;
    const rest = digitsOf(text.trim().replace(/^00/, '+')).slice(code.length);
    const digits = withoutOldPrefix(country.id, rest);
    this.country.set(country);
    if (digits.length > limit(country.id, digits)) {
      this.warning.set(this.tooMany(country, digits.length));
      // Lo que ya estaba escrito no corresponde al país nuevo.
      this.show('');
    } else this.show(digits);
    this.emit();
  }

  private tooMany({ name, id }: Country, count: number) {
    return `El número tiene ${count} dígitos y en ${name} son ${plan(id).max}. Revísalo.`;
  }

  private show(digits: string, caret?: number) {
    this.digits = digits;
    const text = new AsYouType(this.country().id).input(digits);
    this.input.value = text;
    if (caret === undefined || document.activeElement !== this.input) return;
    let position = 0;
    for (let seen = 0; seen < caret && position < text.length; position++)
      if (/\d/.test(text[position])) seen++;
    this.input.setSelectionRange(position, position);
  }

  private emit() {
    if (!this.digits) return this.changed('');
    const number = parsePhoneNumberFromString(this.digits, this.country().id);
    if (number?.isValid()) {
      if (number.country && number.country !== this.country().id)
        this.country.set(find(number.country));
      this.changed(number.number);
    } else this.changed(this.country().prefix + this.digits);
  }

  validate({ value }: AbstractControl): ValidationErrors | null {
    if (!value || value === this.saved) return null;
    const { id, name, prefix } = this.country();
    if (!String(value).startsWith(prefix)) return { phone: 'Completa el prefijo del país.' };
    if (parsePhoneNumberFromString(value)?.isValid()) return null;
    const { min, max, trunk } = plan(id);
    const count = this.digits.length - (trunk && this.digits.startsWith(trunk) ? trunk.length : 0);
    if (count < min) {
      const missing = min - count;
      const total = min === max ? `tiene ${max} dígitos` : `tiene al menos ${min} dígitos`;
      return {
        phone: `${missing === 1 ? 'Falta 1 dígito' : `Faltan ${missing} dígitos`}. Un teléfono de ${name} ${total}.`,
      };
    }
    if (count > max) return { phone: this.tooMany(this.country(), this.digits.length) };
    return { phone: `Este número no existe en ${name}. Revisa los dígitos o cambia el país.` };
  }
}
