import { FieldIssue } from '../../shared/components/feedback/field-issue';
import { Component, inject, signal } from '@angular/core';
import { FormBuilder, ReactiveFormsModule, Validators as V } from '@angular/forms';
import { AdministrationApi } from './administration-api';
import { ReadState, WriteState } from './task-state';

import { DialogService } from '../../shared/services/dialog';
import { Skeleton } from '../../shared/components/feedback/feedback';
@Component({ imports: [FieldIssue, Skeleton, ReactiveFormsModule], templateUrl: './identity.html' })
export class IdentityPage {
  private api = inject(AdministrationApi);
  private dialogs = inject(DialogService);
  readonly read = new ReadState<boolean>();
  readonly work = new WriteState();
  readonly form = inject(FormBuilder).nonNullable.group({
    nombre: ['', [V.required, V.maxLength(150)]],
    logotipo: ['', V.pattern(/^https?:\/\/.+/i)],
    color: ['#81533b', V.pattern(/^#[0-9a-f]{6}$/i)],
    mensaje: ['', V.maxLength(2000)],
    firma: ['', V.maxLength(300)],
    contacto: ['', V.maxLength(300)],
  });
  ngOnInit() {
    void this.load();
  }
  load() {
    return this.read.load(async () => {
      const v = await this.api.identity();
      if (v) this.form.patchValue({ ...v, logotipo: v.logotipo ?? '' });
      return !!v;
    });
  }
  async save() {
    this.form.markAllAsTouched();
    if (this.form.invalid) return;
    const f = this.form.getRawValue();
    const ok = await this.dialogs.run(
      'Guardar identidad empresarial',
      'Se actualizarán los datos de presentación de la empresa.',
      async () => {
        await this.api.saveIdentity({ ...f, logotipo: f.logotipo || null });
      },
      'Guardar identidad',
    );
    if (ok) {
      this.work.success('Identidad guardada', f.nombre);
      await this.load();
    }
  }
}
