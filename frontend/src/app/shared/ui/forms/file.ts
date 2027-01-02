import { Directive, ElementRef, forwardRef, inject, signal } from '@angular/core';
import { ControlValueAccessor, NG_VALUE_ACCESSOR } from '@angular/forms';

// Angular recibe el archivo real. El formulario propietario define formato, tamaño y envío.
@Directive({
  selector: 'input[type=file][dgControl]',
  exportAs: 'dgFile',
  providers: [{ provide: NG_VALUE_ACCESSOR, useExisting: forwardRef(() => DgFile), multi: true }],
  host: { '(change)': 'choose()', '(blur)': 'touched()' },
})
export class DgFile implements ControlValueAccessor {
  private readonly input = inject<ElementRef<HTMLInputElement>>(ElementRef).nativeElement;
  readonly preview = signal('');

  private changed: (value: File | File[] | null) => void = () => {};
  touched = () => {};
  registerOnChange(fn: typeof this.changed) {
    this.changed = fn;
  }
  registerOnTouched(fn: () => void) {
    this.touched = fn;
  }
  setDisabledState(disabled: boolean) {
    this.input.disabled = disabled;
  }
  writeValue(value: File | File[] | null) {
    if (!value || (Array.isArray(value) && !value.length)) this.input.value = '';
    else {
      const transfer = new DataTransfer();
      for (const file of Array.isArray(value) ? value : [value]) transfer.items.add(file);
      this.input.files = transfer.files;
    }
    this.show(Array.isArray(value) ? value[0] : value);
  }
  choose() {
    const files = Array.from(this.input.files ?? []);
    this.show(files[0]);
    this.changed(this.input.multiple ? files : (files[0] ?? null));
  }
  clear() {
    if (this.input.disabled || this.input.readOnly) return;
    this.writeValue(null);
    this.changed(this.input.multiple ? [] : null);
    this.touched();
  }
  private show(file?: File | null) {
    this.release();

    this.preview.set(
      file && /^image\/(jpeg|png|webp|gif|avif)$/.test(file.type) ? URL.createObjectURL(file) : '',
    );
  }
  private release() {
    if (this.preview()) URL.revokeObjectURL(this.preview());
  }
  ngOnDestroy() {
    this.release();
  }
}
