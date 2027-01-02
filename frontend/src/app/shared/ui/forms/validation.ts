import { AbstractControl, ValidationErrors } from '@angular/forms';

export type FieldMessages = Record<string, string | ((data: unknown) => string)>;

export function validationMessage(errors: ValidationErrors | null, messages: FieldMessages = {}) {
  if (!errors) return '';
  const key = Object.keys(errors)[0];
  const data = errors[key];
  const override = messages[key];
  if (override) return typeof override === 'string' ? override : override(data);
  switch (key) {
    case 'server':
      return typeof data === 'string' ? data : 'Revisa el valor indicado.';
    case 'required':
      return 'Completa este campo.';
    case 'email':
      return 'Escribe un correo válido, por ejemplo nombre@empresa.mx.';
    case 'minlength':
      return 'Usa al menos ' + data.requiredLength + ' caracteres.';
    case 'maxlength':
      return 'Usa como máximo ' + data.requiredLength + ' caracteres.';
    case 'min':
      return 'El valor mínimo es ' + data.min + '.';
    case 'max':
      return 'El valor máximo es ' + data.max + '.';
    case 'pattern':
      return 'Usa el formato indicado para este campo.';
    case 'future':
      return 'Selecciona una fecha de hoy o anterior.';
    default:
      return 'Revisa este dato antes de continuar.';
  }
}

export type ServerMessages = Record<string, Record<string, string>>;

// El módulo decide qué códigos y mensajes pueden mostrarse. Nunca se imprime detail o msg.
export function applyFieldIssues(form: AbstractControl, detail: unknown, messages: ServerMessages) {
  const issues = Array.isArray(detail) ? detail : [detail];
  let unassigned = !issues.length;
  for (const issue of issues) {
    const loc = issue?.loc;
    if (!Array.isArray(loc)) {
      unassigned = true;
      continue;
    }
    const path = loc[0] === 'body' ? loc.slice(1) : loc;
    const key = path.join('.');
    const rules = Object.hasOwn(messages, key) ? messages[key] : null;
    const code = issue?.type ?? issue?.code;
    const message = rules && Object.hasOwn(rules, code) ? rules[code] : undefined;
    const control = path.length ? form.get(path) : null;
    if (!control || !message) {
      unassigned = true;
      continue;
    }
    if (!control.hasError('server')) control.setErrors({ ...control.errors, server: message });
    control.markAsTouched();
  }
  return unassigned ? 'No se pudo guardar. Revisa los datos e inténtalo de nuevo.' : '';
}
