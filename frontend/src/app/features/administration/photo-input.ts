import { Component, signal, output, OnDestroy, input } from '@angular/core';
import { NavIcon } from '../../shared/components/icon/icon';
@Component({
  selector: 'dg-photo',
  imports: [NavIcon],
  template: ` <div class="photo-drop" (dragover)="$event.preventDefault()" (drop)="drop($event)">
    @if (preview()) {
      <img [src]="preview()" alt="Vista previa de la fotografía" />
    } @else {
      <dg-icon name="cake" [size]="32" />
    }
    <label class="field"
      >Fotografía del producto<input
        type="file"
        accept="image/jpeg,image/png,image/webp"
        [disabled]="disabled()"
        (change)="pick($event)"
    /></label>
    <small>Arrastra una fotografía JPG, PNG o WebP de hasta 5 MiB.</small>
    @if (preview() || error()) {
      <button type="button" class="btn" [disabled]="disabled()" (click)="choose(null)">
        Quitar selección
      </button>
    }
    @if (error()) {
      <span role="alert">{{ error() }}</span>
    }
  </div>`,
})
export class PhotoInput implements OnDestroy {
  readonly invalid = output<boolean>();
  readonly disabled = input(false);
  readonly changed = output<File | null>();
  readonly preview = signal('');
  readonly error = signal('');
  private objectUrl = '';

  async choose(file: File | null) {
    if (this.disabled()) return;
    this.clearPreview();
    this.changed.emit(null);
    this.invalid.emit(!!file);
    if (!file) return;
    if (!['image/jpeg', 'image/png', 'image/webp'].includes(file.type) ||
        file.size === 0 || file.size > 5 * 1024 * 1024) {
      this.error.set('Selecciona una imagen válida de hasta 5 MiB.');
      return;
    }

    const url = URL.createObjectURL(file);
    this.objectUrl = url;
    const image = new Image();
    image.src = url;
    try {
      await image.decode();
    } catch {
      if (this.objectUrl === url) {
        this.clearPreview();
        this.error.set('No se pudo leer la imagen. Selecciona otra fotografía.');
      }
      return;
    }
    if (this.objectUrl !== url) return;
    this.preview.set(url);
    this.invalid.emit(false);
    this.changed.emit(file);
  }

  clearPreview() {
    if (this.objectUrl) URL.revokeObjectURL(this.objectUrl);
    this.objectUrl = '';
    this.preview.set('');
    this.error.set('');
  }

  pick(e: Event) {
    const input = e.target as HTMLInputElement;
    this.choose(input.files?.[0] ?? null);
    input.value = '';
  }
  drop(e: DragEvent) {
    e.preventDefault();
    if (e.dataTransfer?.files[0]) this.choose(e.dataTransfer.files[0]);
  }
  ngOnDestroy() {
    this.clearPreview();
  }
}
