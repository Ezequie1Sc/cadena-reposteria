import { FormControl, FormRecord, ValidatorFn, Validators } from '@angular/forms';
import type { CatalogRecord, Field, Scalar } from './definitions';

const today = () => new Date().toLocaleDateString('sv-SE');

export function fieldChecks(field: Field, editing: boolean): ValidatorFn[] {
  const checks: ValidatorFn[] = [];
  if (field.required && !(editing && field.kind === 'password')) checks.push(Validators.required);
  if (field.minLength) checks.push(Validators.minLength(field.minLength));
  if (field.maxLength) checks.push(Validators.maxLength(field.maxLength));
  if (field.min !== undefined) checks.push(Validators.min(field.min));
  if (field.max !== undefined) checks.push(Validators.max(field.max));
  if (field.pattern) checks.push(Validators.pattern(field.pattern));
  if (field.kind === 'integer') checks.push(Validators.pattern(/^\d+$/));
  if (field.kind === 'decimal') checks.push(Validators.pattern(/^-?\d+(\.\d+)?$/));
  if (field.kind === 'email')
    checks.push(Validators.email, Validators.pattern(/^[^\s@]+@[^\s@]+\.[^\s@]+$/));
  if (field.kind === 'date')
    checks.push((c) => (c.value && c.value > today() ? { future: true } : null));
  if (field.required && field.kind !== 'password')
    checks.push((c) =>
      typeof c.value === 'string' && !c.value.trim() ? { required: true } : null,
    );
  return checks;
}

// POST omite los vacíos. PATCH envía solo lo modificado y usa null para vaciar un campo.
export function catalogBody(
  fields: Field[],
  form: FormRecord<FormControl<string>>,
  row: CatalogRecord | null,
) {
  const body: Record<string, Scalar> = {};
  for (const f of fields) {
    const c = form.controls[f.key];
    if (c.disabled || (row && !c.dirty)) continue;
    const value = f.kind === 'password' ? c.value : String(c.value ?? '').trim();
    if (!value && (!row || f.kind === 'password')) continue;
    body[f.key] =
      value === '' ? null : f.kind === 'select' || f.kind === 'integer' ? Number(value) : value;
  }
  return body;
}
