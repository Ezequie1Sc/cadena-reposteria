import { HttpErrorResponse } from '@angular/common/http';
import { errorMessage } from '../../core/http/api';

export type AccountField =
  'nombre' | 'apellido' | 'email' | 'telefono' | 'username' | 'puesto' | 'sucursal_id' | 'permisos';
export type AccountIssues = Partial<Record<AccountField | 'general', string>>;
export interface AccountContext {
  employee: boolean;
  editing: boolean;
}

const invalid: Record<AccountField, string> = {
  nombre: 'Revisa el nombre. Usa de 1 a 100 caracteres.',
  apellido: 'Revisa el apellido. Usa de 1 a 100 caracteres.',
  email: 'Ingresa un correo electrónico válido, por ejemplo nombre@correo.com.',
  telefono: 'Revisa el teléfono. Usa de 10 a 20 caracteres.',
  username:
    'Revisa el nombre de usuario. Usa de 3 a 50 letras, números, puntos, guiones o guiones bajos.',
  puesto: 'Revisa el puesto. Usa de 1 a 100 caracteres.',
  sucursal_id: 'Esta sucursal no está habilitada. Selecciona otra.',
  permisos: 'Revisa los permisos seleccionados.',
};
const duplicate: Partial<Record<AccountField, string>> = {
  username: 'Ese nombre de usuario ya está en uso. Elige otro.',
  email: 'Este correo electrónico ya está registrado. Usa otro o deja el campo vacío.',
  telefono: 'Este teléfono ya está registrado. Usa otro o deja el campo vacío.',
};

// Rechazos conocidos del servidor, con la forma de resolverlos.
const known: Record<string, string> = {
  'Vuelve a iniciar sesión para confirmar la operación':
    'Confirma tu identidad y envía de nuevo la operación. Tus datos siguen aquí.',
  'La identidad o asignación entra en conflicto con un registro existente':
    'El nombre de usuario o el correo ya pertenecen a otra cuenta. Cambia el dato repetido y vuelve a guardar.',
  'Cierra el turno antes del cambio':
    'El empleado tiene un turno de caja abierto. Ciérralo y vuelve a intentarlo.',
  'Reasigna las entregas o concilia el efectivo pendiente':
    'El empleado tiene entregas en curso o efectivo por conciliar. Resuélvelo y vuelve a intentarlo.',
  'Empleado dado de baja': 'Este empleado está dado de baja y ya no admite cambios.',
  'El rol solicitado está inactivo':
    'Este tipo de cuenta está desactivado en el sistema. No se pueden registrar cuentas nuevas.',
  'Cuenta no encontrada': 'La cuenta ya no existe. Cierra esta ventana y actualiza el listado.',
};

function detailOf(error: HttpErrorResponse): unknown {
  let body = error.error;
  if (typeof body === 'string') {
    try {
      body = JSON.parse(body);
    } catch {
      body = null;
    }
  }
  return body?.detail;
}

function fieldIn(text: string) {
  const fields: AccountField[] = [];
  if (/\b(username|usuario|nombre de usuario)\b/i.test(text)) fields.push('username');
  if (/\b(email|correo)\b/i.test(text)) fields.push('email');
  if (/\btel[eé]fono\b/i.test(text)) fields.push('telefono');
  if (/\bsucursal(?:_id)?\b/i.test(text)) fields.push('sucursal_id');
  if (/\bpermisos?\b/i.test(text)) fields.push('permisos');
  if (/\bpuesto\b/i.test(text)) fields.push('puesto');
  if (/\bapellido\b/i.test(text)) fields.push('apellido');
  if (/\bnombre\b(?! de usuario)/i.test(text)) fields.push('nombre');
  return fields.length === 1 ? fields[0] : undefined;
}

/** Aviso para las operaciones sobre una cuenta, que no tienen campos. */
export function operationIssue(error: unknown): string {
  const detail = error instanceof HttpErrorResponse ? detailOf(error) : null;
  return typeof detail === 'string' && Object.hasOwn(known, detail)
    ? known[detail]
    : errorMessage(error);
}

// Solo traducimos los datos reconocibles. El detalle original puede incluir texto técnico.
export function accountIssues(error: unknown, context: AccountContext): AccountIssues {
  const noun = context.employee ? 'empleado' : 'administrador';
  const fallback = context.editing
    ? 'No se pudieron confirmar los cambios. Consulta la cuenta antes de reintentar.'
    : `No se pudo confirmar el registro. Consulta la lista de ${context.employee ? 'empleados' : 'administradores'} antes de reintentar.`;
  if (!(error instanceof HttpErrorResponse)) return { general: fallback };
  const general: Record<number, string> = {
    0: context.editing
      ? 'No hay conexión con el servidor. Comprueba tu conexión y vuelve a guardar.'
      : `No hay conexión con el servidor. Comprueba tu conexión y consulta si se registró el ${noun}.`,
    403: `No tienes autorización para ${context.editing ? 'modificar esta cuenta' : 'registrar esta cuenta'}.`,
    409: `No se pudo guardar por un conflicto. Comprueba los datos del ${noun}.`,
    422: `El servidor rechazó los datos. Revisa la información del ${noun}.`,
    429: 'Demasiados intentos. Espera un momento antes de volver a guardar.',
  };
  const detail = detailOf(error);
  if (typeof detail === 'string' && Object.hasOwn(known, detail)) return { general: known[detail] };
  if (detail === 'La cuenta requiere un identificador de acceso')
    return {
      email: 'Esta cuenta no tiene nombre de usuario. Conserva un correo para que pueda entrar.',
    };
  if (![400, 404, 409, 422].includes(error.status))
    return { general: general[error.status] ?? fallback };
  const issues: AccountIssues = {};
  for (const item of Array.isArray(detail) ? detail : [detail]) {
    const message = typeof item === 'string' ? item : typeof item?.msg === 'string' ? item.msg : '';
    const key = Array.isArray(item?.loc)
      ? item.loc.find((part: unknown) => typeof part === 'string' && Object.hasOwn(invalid, part))
      : undefined;
    const field: AccountField | undefined = key ?? fieldIn(message);
    const repeated =
      /ya (?:existe|est[aá] (?:registrad|asignad|ocupad|en uso)|se (?:usa|encuentra registrad)|fue registrad|registrad)|en uso|duplicad|ocupado|already (?:exists|in use)|duplicate|unique/i.test(
        message,
      );
    if (!field) {
      issues.general = repeated
        ? 'Algunos datos ya están registrados. Revisa el usuario y los datos de contacto.'
        : (general[error.status] ?? fallback);
      continue;
    }
    const limit = item?.ctx?.min_length ?? item?.ctx?.max_length;
    if (repeated && duplicate[field]) issues[field] = duplicate[field];
    else if (Number.isInteger(limit) && limit > 0 && item?.type === 'string_too_short')
      issues[field] = 'Ingresa al menos ' + limit + ' caracteres.';
    else if (Number.isInteger(limit) && limit > 0 && item?.type === 'string_too_long')
      issues[field] = 'Usa como máximo ' + limit + ' caracteres.';
    else issues[field] = invalid[field];
  }
  return Object.keys(issues).length ? issues : { general: general[error.status] ?? fallback };
}
