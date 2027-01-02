import { HttpErrorResponse } from '@angular/common/http';
import { AbstractControl, FormArray, FormGroup } from '@angular/forms';
import { errorMessage } from '../../../core/http/api';

export interface KnownIssue {
  /** Campo responsable. Sin él, el texto se muestra como aviso general. */
  field?: string;
  text: string;
}

function setIssue(control: AbstractControl, server: string) {
  control.setErrors({ ...control.errors, server });
  control.markAsTouched();
}

/**
 * Asocia un rechazo del servidor a sus campos y devuelve el aviso general, si queda alguno.
 * Los mensajes técnicos de validación nunca se muestran.
 */
export function applyServerIssues(
  form: AbstractControl,
  error: unknown,
  names: Record<string, string>,
  known: Record<string, KnownIssue> = {},
): string {
  if (!(error instanceof HttpErrorResponse)) return errorMessage(error);
  const detail = error.error?.detail;
  if (typeof detail === 'string' && Object.hasOwn(known, detail)) {
    const { field, text } = known[detail];
    const control = field ? form.get(field) : null;
    if (!control) return text;
    setIssue(control, text);
    return '';
  }
  if (!Array.isArray(detail)) return errorMessage(error);
  let pending = !detail.length;
  for (const issue of detail) {
    const loc: (string | number)[] = Array.isArray(issue?.loc) ? issue.loc : [];
    const path = loc[0] === 'body' ? loc.slice(1) : loc;
    const control = path.length ? form.get(path) : null;
    if (!control) {
      pending = true;
      continue;
    }
    const name = names[String(path.at(-1))] ?? 'este dato';
    const { min_length, max_length } = issue.ctx ?? {};
    setIssue(
      control,
      issue.type === 'string_too_short' && min_length > 1
        ? `Usa al menos ${min_length} caracteres.`
        : issue.type === 'string_too_long' && max_length
          ? `Usa como máximo ${max_length} caracteres.`
          : issue.type === 'missing' || issue.type === 'string_too_short'
            ? `Ingresa ${name}.`
            : `El servidor no aceptó ${name}. Revisa su formato.`,
    );
  }
  return pending ? 'El servidor rechazó los datos. Revisa la información antes de guardar.' : '';
}

/** Un rechazo anterior del servidor no impide volver a enviar. */
export function clearServerIssues(control: AbstractControl) {
  if (control instanceof FormGroup || control instanceof FormArray)
    Object.values(control.controls).forEach((child) => clearServerIssues(child as AbstractControl));
  if (control.hasError('server')) control.updateValueAndValidity();
}
