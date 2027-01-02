import { Component, signal, output, OnDestroy, input } from '@angular/core';
import { NavIcon } from '../../shared/components/icon/icon';
import { imageIcon, uploadIcon } from '../admin/catalog/icons';

let sequence = 0;
@Component({
  selector: 'dg-photo',
  imports: [NavIcon],
  styleUrl: './photo-input.css',
  template: `<div
    class="drop"
    [class.over]="over()"
    [class.bad]="error()"
    (dragover)="$event.preventDefault(); over.set(!disabled())"
    (dragleave)="over.set(false)"
    (drop)="drop($event)"
  >
    <div class="frame">
      @if (preview()) {
        <img [src]="preview()" alt="Vista previa de la fotografía" />
        <span class="tag">Sin guardar</span>
      } @else if (current()) {
        <img [src]="current()" alt="Fotografía actual del producto" />
      } @else {
        <dg-icon [name]="image" [size]="34" />
      }
    </div>
    <div class="info">
      <strong>{{ name() || 'Fotografía del producto' }}</strong>
      <small [id]="id + '-help'"
        >Arrastra una imagen o elígela desde tu equipo. JPG, PNG o WebP de hasta 5 MiB.</small
      >
      <div class="tools">
        <label class="pick" [class.off]="disabled()"
          ><dg-icon [name]="upload" [size]="17" />{{
            preview() || current() ? 'Reemplazar' : 'Elegir fotografía'
          }}<input
            type="file"
            accept="image/jpeg,image/png,image/webp"
            aria-label="Fotografía del producto"
            [attr.aria-describedby]="error() ? id + '-error' : id + '-help'"
            [attr.aria-invalid]="error() ? 'true' : null"
            [disabled]="disabled()"
            (change)="pick($event)"
        /></label>
        @if (preview() || error()) {
          <button type="button" [disabled]="disabled()" (click)="choose(null)">
            <dg-icon name="trash" [size]="17" />Quitar selección
          </button>
        }
      </div>
      @if (error()) {
        <p role="alert" [id]="id + '-error'">{{ error() }}</p>
      }
    </div>
  </div>`,
})
export class PhotoInput implements OnDestroy {
  readonly invalid = output<boolean>();
  readonly disabled = input(false);
  /** Fotografía ya guardada. Se muestra mientras no haya otra seleccionada. */
  readonly current = input('');
  readonly changed = output<File | null>();
  readonly preview = signal('');
  readonly error = signal('');
  readonly name = signal('');
  readonly over = signal(false);
  readonly image = imageIcon;
  readonly upload = uploadIcon;
  readonly id = 'dg-photo-' + ++sequence;
  private objectUrl = '';

  async choose(file: File | null) {
    if (this.disabled()) return;
    this.clearPreview();
    this.changed.emit(null);
    this.invalid.emit(!!file);
    if (!file) return;
    const problem = !['image/jpeg', 'image/png', 'image/webp'].includes(file.type)
      ? 'El archivo no es JPG, PNG ni WebP.'
      : file.size === 0
        ? 'El archivo está vacío.'
        : file.size > 5 * 1024 * 1024
          ? `La fotografía pesa ${(file.size / 1024 / 1024).toFixed(1)} MiB.`
          : '';
    if (problem) {
      this.error.set(problem + ' Selecciona una imagen válida de hasta 5 MiB.');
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
    this.name.set(file.name);
    this.invalid.emit(false);
    this.changed.emit(file);
  }

  clearPreview() {
    if (this.objectUrl) URL.revokeObjectURL(this.objectUrl);
    this.objectUrl = '';
    this.preview.set('');
    this.name.set('');
    this.error.set('');
  }

  pick(e: Event) {
    const input = e.target as HTMLInputElement;
    this.choose(input.files?.[0] ?? null);
    input.value = '';
  }
  drop(e: DragEvent) {
    e.preventDefault();
    this.over.set(false);
    if (e.dataTransfer?.files[0]) this.choose(e.dataTransfer.files[0]);
  }
  ngOnDestroy() {
    this.clearPreview();
  }
}
