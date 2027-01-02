import { HttpErrorResponse } from '@angular/common/http';
import type { AbstractControl } from '@angular/forms';
import type { AlertTone } from '../../shared/ui/alert';
import type { BadgeTone } from '../../shared/ui/badge';
import type { KnownIssue } from '../../shared/ui/forms/server-issues';
import type { FieldMessages } from '../../shared/ui/forms/validation';
import type { Field } from './actions';
import { Entry, Resource, amount, facts } from './models';

const tones: Record<string, BadgeTone> = {
  APROBADO: 'positive',
  CONFIRMADA: 'positive',
  PAGADO: 'positive',
  ENTREGADO: 'positive',
  EMITIDA: 'positive',
  LISTO: 'accent',
  LISTO_PARA_RECOGER: 'accent',
  LISTO_PARA_ENVIO: 'accent',
  CONFIRMADO: 'info',
  PREPARANDO: 'info',
  EN_PROCESO: 'info',
  EN_CAMINO: 'info',
  PENDIENTE: 'warning',
  RECIBIDO: 'warning',
  'SIN PAGO CONFIRMADO': 'warning',
  CANCELADA: 'negative',
  CANCELADO: 'negative',
  RECHAZADO: 'negative',
  VENCIDO: 'negative',
  ENTREGA_FALLIDA: 'negative',
};
export const stateTone = (state: string | null | undefined): BadgeTone =>
  tones[state ?? ''] ?? 'neutral';

/** Situación del cobro según el estado que devolvió el servidor. */
export function paymentNotice(row: Entry): { tone: AlertTone; text: string } | null {
  switch (row.estado) {
    case 'APROBADO':
      return { tone: 'positive', text: 'El servidor confirmó este pago.' };
    case 'PENDIENTE':
      return { tone: 'warning', text: 'Este pago aún no está confirmado.' };
    case 'EN_PROCESO':
      return { tone: 'info', text: 'El proveedor todavía está procesando este pago.' };
    case 'RECHAZADO':
      return { tone: 'negative', text: 'Este pago fue rechazado. No se registró ningún cobro.' };
    case 'VENCIDO':
      return { tone: 'negative', text: 'El plazo para pagar terminó sin un cobro confirmado.' };
    default:
      return null;
  }
}

interface Group {
  title: string;
  icon: string;
  labels: string[];
}
const groups: Group[] = [
  {
    title: 'Operación',
    icon: 'info',
    labels: [
      'ID',
      'Sucursal',
      'Cliente',
      'Empleado',
      'Tipo',
      'Venta',
      'Pedido',
      'Vencimiento',
      'Dirección',
      'Notas',
    ],
  },
  {
    title: 'Cobro',
    icon: 'payment',
    labels: ['Moneda', 'Proveedor', 'Referencia', 'Verificado por', 'Verificado el'],
  },
  {
    title: 'Datos fiscales',
    icon: 'invoice',
    labels: [
      'Razón social',
      'RFC',
      'Tipo de persona',
      'Régimen fiscal',
      'Uso de CFDI',
      'CP fiscal',
      'Domicilio fiscal',
      'Correo fiscal',
    ],
  },
  {
    title: 'Emisión externa',
    icon: 'success',
    labels: ['UUID', 'Proveedor', 'Referencia externa', 'Emisión externa'],
  },
];
/** Datos del registro por secciones. Los importes se muestran aparte, en el resumen. */
export function factGroups(row: Entry, kind: Resource) {
  const all = facts(row, kind);
  return groups
    .filter((group) => group.title !== (kind === 'facturas' ? 'Cobro' : 'Emisión externa'))
    .map((group) => ({
      ...group,
      facts: group.labels.flatMap((label) => all.filter((fact) => fact.label === label)),
    }))
    .filter((group) => group.facts.length);
}
export const wideFact = (label: string) =>
  ['Dirección', 'Notas', 'Domicilio fiscal', 'UUID'].includes(label);

/** Importes devueltos por el servidor, sin recalcular. */
export function totals(row: Entry) {
  const source = row.monto || row.total ? row : (row.venta ?? row);
  const total = row.monto || row.total || row.venta?.total;
  const lines = [
    { label: 'Subtotal', value: source.subtotal },
    { label: 'Descuento', value: source.descuento },
  ].filter((line): line is { label: string; value: string } => !!line.value);
  return total
    ? {
        label: row.monto ? 'Importe del pago' : 'Total',
        total: amount(total),
        currency: row.moneda ?? 'MXN',
        lines: lines.map((line) => ({
          label: line.label,
          value:
            (line.label === 'Descuento' && Number(line.value) > 0 ? '−' : '') + amount(line.value),
        })),
      }
    : null;
}

const hints: Record<string, string> = {
  cliente_id: 'Lo encuentras en Clientes, junto al nombre.',
  referencia: 'Folio de la terminal, transferencia o depósito.',
  reembolso_referencia: 'Folio de la devolución que ya realizaste.',
  uso_cfdi: 'Una letra y dos números, por ejemplo G03.',
  regimen_fiscal: 'Tres números, por ejemplo 616.',
};
const icons: Record<string, string> = {
  sucursal_id: 'store',
  cliente_id: 'user',
  metodo: 'payment',
  referencia: 'ticket',
  reembolso_referencia: 'ticket',
  rfc: 'invoice',
  tipo_persona: 'user',
  razon_social: 'store',
};
export const look = (field: Field) => ({
  hint: hints[field.name] ?? '',
  icon: icons[field.name] ?? '',
  wide:
    field.type === 'textarea' ||
    ['direccion_fiscal', 'razon_social', 'uuid', 'reembolso_referencia'].includes(field.name),
});
export const choiceLabel = (value: string, label: string) =>
  ({ FISICA: 'Persona física', MORAL: 'Persona moral' })[value] ?? label;

export const fieldNames: Record<string, string> = {
  sucursal_id: 'la sucursal',
  cliente_id: 'el cliente',
  notas: 'las notas',
  metodo: 'el método de pago',
  referencia: 'la referencia',
  motivo: 'el motivo',
  reembolso_referencia: 'la referencia de la devolución',
  tipo_persona: 'el tipo de persona',
  rfc: 'el RFC',
  razon_social: 'la razón social',
  uso_cfdi: 'el uso de CFDI',
  codigo_postal_fiscal: 'el código postal',
  regimen_fiscal: 'el régimen fiscal',
  direccion_fiscal: 'el domicilio fiscal',
  email_fiscal: 'el correo fiscal',
  uuid: 'el UUID',
  proveedor: 'el proveedor',
  referencia_proveedor: 'la referencia del proveedor',
  fecha_emision: 'la fecha de emisión',
  sesion_id: 'el turno de caja',
  estado: 'el estado',
  empleado_id: 'el repartidor',
  efectivo_recibido: 'el efectivo recibido',
};

function rfcIssue(value: string, company: boolean) {
  const size = company ? 12 : 13;
  const kind = company ? 'persona moral' : 'persona física';
  if (/[a-zñ]/.test(value)) return 'Escribe el RFC en mayúsculas.';
  if (/[^A-ZÑ&0-9]/.test(value)) return 'El RFC no lleva espacios ni guiones.';
  if (value.length !== size)
    return `El RFC de una ${kind} tiene ${size} caracteres. Ahora tiene ${value.length}.`;
  return `Usa ${company ? 'tres' : 'cuatro'} letras, seis números de la fecha y tres caracteres finales.`;
}
function formatIssue(field: Field, value: string, company: boolean) {
  switch (field.name) {
    case 'rfc':
      return rfcIssue(value, company);
    case 'uso_cfdi':
      return 'Usa una letra mayúscula y dos números, por ejemplo G03.';
    case 'codigo_postal_fiscal':
      return 'El código postal tiene cinco números, por ejemplo 97000.';
    case 'regimen_fiscal':
      return 'El régimen tiene tres números, por ejemplo 616.';
    case 'uuid':
      return 'Copia el UUID completo: 32 caracteres en cinco grupos separados por guiones.';
  }
  return field.type === 'number' ? 'Usa un número entero, sin decimales.' : 'Revisa el formato.';
}
/** Textos que explican qué corregir. Las reglas siguen definidas en actions.ts. */
export function fieldMessages(
  field: Field,
  control: AbstractControl,
  company: () => boolean,
): FieldMessages {
  const noun = fieldNames[field.name] ?? 'este dato';
  const length = () => String(control.value ?? '').length;
  const format = () => formatIssue(field, String(control.value ?? ''), company());
  return {
    required:
      field.type === 'checkbox'
        ? 'Marca la casilla después de comprobarlo.'
        : `${field.type === 'select' || field.name === 'sucursal_id' ? 'Selecciona' : 'Ingresa'} ${noun}.`,
    minlength: () => `Usa al menos ${field.min} caracteres. Ahora tiene ${length()}.`,
    maxlength: () => `Usa como máximo ${field.max} caracteres. Ahora tiene ${length()}.`,
    min: 'Usa un ID mayor que 0.',
    pattern: format,
    email: 'Escribe un correo completo, por ejemplo facturas@empresa.mx.',
    future: 'La emisión no puede ser posterior a este momento.',
  };
}

const client = (text: string): KnownIssue => ({ field: 'cliente_id', text });
/** Rechazos conocidos del servidor y el campo que los corrige. */
export const knownIssues: Record<string, KnownIssue> = {
  'Cliente no encontrado': client('No existe un cliente con este ID. Compruébalo en Clientes.'),
  'El cliente está inactivo': client('Este cliente está inactivo. Reactívalo o usa otro.'),
  'Cliente no disponible': client('Este cliente no está disponible. Comprueba su ID y su estado.'),
  'Cliente distinto al de la venta': client('La venta pertenece a otro cliente.'),
  'Administrador debe asociar al cliente para facturar venta anónima': client(
    'Indica el cliente que se vinculará a la venta.',
  ),
  'Sucursal no encontrada': {
    field: 'sucursal_id',
    text: 'Esta sucursal ya no existe. Elige otra.',
  },
  'La sucursal está inactiva': {
    field: 'sucursal_id',
    text: 'Esta sucursal está inactiva. Elige otra.',
  },
  'Falta inventario en la sucursal': {
    text: 'Un producto no tiene inventario en la sucursal. Quítalo o elige otra sucursal.',
  },
  'El pago debe cubrir exactamente el total': {
    text: 'El total de la operación cambió. Cierra este formulario y vuelve a abrir el registro.',
  },
  'Método incompatible con la cotización': {
    field: 'metodo',
    text: 'El pedido se cotizó con otro método de pago. Elige el que indicó el cliente.',
  },
  'Método de pago no disponible': {
    field: 'metodo',
    text: 'Este método ya no está disponible. Elige otro.',
  },
  'La operación ya tiene un pago activo': {
    text: 'Esta operación ya tiene un pago en curso. Revísalo en Pagos antes de registrar otro.',
  },
  'El pago ya fue procesado': {
    text: 'Este pago ya se procesó. Cierra el formulario para ver su estado actual.',
  },
  'Ya existe una solicitud de esta venta': {
    text: 'Esta venta ya tiene una solicitud de factura. Consúltala en Facturas.',
  },
  'Fecha de emisión futura': {
    field: 'fecha_emision',
    text: 'La emisión no puede ser posterior a este momento.',
  },
  'Se requiere referencia de cancelación fiscal externa': {
    field: 'referencia_proveedor',
    text: 'Escribe la referencia de la cancelación ante el proveedor.',
  },
  'Conciliar los pagos pendientes antes de cancelar': {
    text: 'La venta tiene pagos pendientes. Resuélvelos en Pagos antes de cancelar.',
  },
  'Registra primero la cancelación fiscal externa': {
    text: 'La venta tiene una factura. Cancela primero la solicitud en Facturas.',
  },
  'Una venta presencial cobrada requiere una devolución': {
    text: 'Esta venta ya se cobró en mostrador. Usa Devoluciones de mostrador.',
  },
  'Sesión de caja no encontrada': {
    field: 'sesion_id',
    text: 'No existe un turno con este ID. Compruébalo en Cajas.',
  },
  'Caja cerrada': { field: 'sesion_id', text: 'Este turno ya está cerrado. Usa uno abierto.' },
  'Abre una sesión de caja de la sucursal para conciliar': {
    field: 'sesion_id',
    text: 'Usa un turno abierto de la sucursal de este pedido.',
  },
  'Efectivo insuficiente en caja': {
    field: 'sesion_id',
    text: 'Este turno no tiene efectivo suficiente para el reembolso.',
  },
  'Registra la referencia del reembolso externo verificado': {
    field: 'referencia',
    text: 'La venta no se cobró en efectivo. Escribe la referencia del reembolso externo.',
  },
  'Cantidad superior al saldo devolvible': {
    text: 'Una cantidad supera lo que aún se puede devolver. Revisa las devoluciones anteriores.',
  },
  'Empleado sin permiso de reparto': {
    field: 'empleado_id',
    text: 'Esta persona no tiene permiso de reparto. Elige otra.',
  },
  'Repartidor no disponible': {
    field: 'empleado_id',
    text: 'No hay un repartidor activo con este ID en la sucursal.',
  },
  'Registra el efectivo recibido suficiente': {
    field: 'efectivo_recibido',
    text: 'El efectivo recibido no cubre el total del pedido.',
  },
  'Se requiere motivo': { field: 'motivo', text: 'Explica el motivo.' },
  'Indica motivo de incidencia': { field: 'motivo', text: 'Explica qué ocurrió con la entrega.' },
  'Transición no permitida': {
    text: 'El registro cambió de estado. Ciérralo y vuelve a abrirlo antes de continuar.',
  },
};
/** Las respuestas de existencias incluyen el nombre del producto: se muestran completas. */
export const isStockIssue = (error: unknown) =>
  error instanceof HttpErrorResponse &&
  typeof error.error?.detail === 'string' &&
  /^(Existencias insuficientes para|El producto|Producto \d)/.test(error.error.detail);
