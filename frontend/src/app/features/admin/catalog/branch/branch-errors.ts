import { HttpErrorResponse } from '@angular/common/http';
import type { AbstractControl } from '@angular/forms';
import { errorMessage } from '../../../../core/http/api';
import { applyFieldIssues, ServerMessages } from '../../../../shared/ui/forms/validation';

const limits = {
  nombre: 100,
  direccion: 255,
  ciudad: 100,
  estado: 100,
  codigo_postal: 10,
  telefono: 20,
};
const labels: Record<keyof typeof limits, string> = {
  nombre: 'el nombre',
  direccion: 'la dirección',
  ciudad: 'la ciudad',
  estado: 'el estado',
  codigo_postal: 'el código postal',
  telefono: 'el teléfono',
};
const messages: ServerMessages = {};
for (const key of Object.keys(limits) as (keyof typeof limits)[]) {
  const missing = 'Ingresa ' + labels[key] + '.';
  messages[key] = {
    missing,
    string_too_short: missing,
    string_too_long:
      key === 'telefono'
        ? 'El servidor no admite este teléfono. Revísalo.'
        : 'Usa como máximo ' + limits[key] + ' caracteres.',
    string_type: 'Revisa ' + labels[key] + '.',
    value_error: 'Revisa ' + labels[key] + '.',
  };
}
const location = 'El servidor rechazó la ubicación. Vuelve a confirmarla en el mapa.';
for (const key of ['latitud', 'longitud']) {
  messages[key] = Object.fromEntries(
    [
      'greater_than_equal',
      'less_than_equal',
      'finite_number',
      'decimal_parsing',
      'decimal_type',
      'value_error',
    ].map((code) => [code, location]),
  );
}

/** Asigna los errores reconocidos a su campo. Devuelve el aviso general si queda alguno. */
export function applyBranchError(form: AbstractControl, error: unknown): string {
  if (!(error instanceof HttpErrorResponse)) return errorMessage(error);
  const detail = error.error?.detail;
  if (error.status === 422 && Array.isArray(detail))
    return applyFieldIssues(form, detail, messages);
  return errorMessage(error);
}
