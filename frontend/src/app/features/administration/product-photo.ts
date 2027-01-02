import { Component, input, inject, signal, output, viewChild } from '@angular/core';
import { AdministrationApi, Photo } from './administration-api';
import { PhotoInput } from './photo-input';
import { DgAlert } from '../../shared/ui/alert';
import { DgButton } from '../../shared/ui/button';
import { WriteState, digest } from './task-state';
import { rememberPhoto } from './photo-receipt';
import { DialogService } from '../../shared/services/dialog';
@Component({
  selector: 'dg-product-photo',
  imports: [DgAlert, DgButton, PhotoInput],
  template: `<section class="photo-manager" aria-label="Fotografía del catálogo">
    <dg-photo [current]="url()" [disabled]="work.busy()" (changed)="file.set($event)" />
    @if (work.busy()) {
      <label class="photo-progress"
        >Subiendo fotografía <progress max="100" [attr.value]="progress()"></progress
      ></label>
    }
    @if (work.error()) {
      <dg-alert tone="negative">{{ work.error() }}</dg-alert>
    }
    <div class="actions">
      <button type="button" dgButton [busy]="work.busy()" [disabled]="!file()" (click)="replace()">
        {{ work.busy() ? 'Procesando…' : 'Guardar fotografía' }}
      </button>
      @if (receipt()) {
        <button type="button" dgButton="secondary" [disabled]="work.busy()" (click)="remove()">
          Retirar fotografía
        </button>
      } @else if (url()) {
        <small>Puedes reemplazarla. Solo se retiran fotografías subidas en esta sesión.</small>
      }
    </div>
  </section>`,
  styles: `
    .photo-manager {
      display: grid;
      gap: 12px;
      margin: 16px 0 0;
    }
    .actions {
      display: flex;
      flex-wrap: wrap;
      align-items: center;
      gap: 10px;
      margin: 0;
    }
    small {
      flex: 1 1 200px;
      font: var(--dg-help);
      color: var(--dg-subtle);
    }
  `,
})
export class ProductPhoto {
  readonly id = input.required<number>();
  readonly url = input.required<string>();
  readonly updated = output<string>();
  readonly work = new WriteState();
  private picker = viewChild(PhotoInput);
  private api = inject(AdministrationApi);
  private dialog = inject(DialogService);
  readonly file = signal<File | null>(null);
  progress = signal<number | null>(null);
  receipt(): Photo | null {
    try {
      const p = JSON.parse(sessionStorage.getItem('dg-photo-' + this.id()) ?? 'null');
      return p?.producto_id === this.id() &&
        p.url === this.url() &&
        Number.isSafeInteger(p.imagen_id)
        ? p
        : null;
    } catch {
      return null;
    }
  }
  replace() {
    const f = this.file();
    if (!f) return;
    return this.work.run(async () => {
      const key = await this.work.intent('fotografia', [
        this.id(),
        await digest(await f.arrayBuffer()),
      ]);
      this.progress.set(null);
      const r = await this.api.upload<Photo>(
        '/administracion/productos/' + this.id() + '/imagen',
        f,
        key,
        (n) => this.progress.set(n),
      );
      rememberPhoto(r);
      this.updated.emit(r.url);
      this.work.success('Fotografía actualizada', 'El catálogo ya utiliza la imagen confirmada.');
      this.file.set(null);
      this.picker()?.clearPreview();
    });
  }
  async remove() {
    const r = this.receipt();
    if (!r) return;
    const ok = await this.dialog.run(
      'Retirar fotografía',
      'El producto quedará sin esta imagen y se programará su limpieza.',
      async () => {
        await this.api.removePhoto(this.id(), r.imagen_id);
      },
      'Retirar',
      true,
    );
    if (ok) {
      this.updated.emit('');
      try {
        sessionStorage.removeItem('dg-photo-' + r.producto_id);
      } catch {}
      this.work.success('Fotografía retirada', 'El servidor confirmó el cambio.');
    }
  }
}
