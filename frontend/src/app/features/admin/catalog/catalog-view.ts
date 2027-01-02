import type { AbstractControl } from '@angular/forms';
import type { LucideIconData } from '@lucide/angular';
import type { FieldMessages } from '../../../shared/ui/forms/validation';
import type { KnownIssue } from '../../../shared/ui/forms/server-issues';
import type { CatalogName, Field } from './definitions';
import { barcodeIcon, calendarIcon, mailIcon, textIcon } from './icons';
import { phoneIcon } from './branch/icons';

type Icon = string | LucideIconData;
export interface Section {
  title: string;
  icon: Icon;
  keys: string[];
}
interface Look {
  icon?: Icon;
  placeholder?: string;
  hint?: string;
  /** Cómo se nombra el dato en los mensajes. */
  noun: string;
}

/** Secciones de los formularios y de los detalles. */
export const sections: Record<CatalogName, Section[]> = {
  productos: [
    {
      title: 'Información del producto',
      icon: 'cake',
      keys: ['nombre', 'categoria_id', 'descripcion'],
    },
    { title: 'Venta', icon: 'tags', keys: ['precio', 'codigo_barras', 'sku'] },
  ],
  categorias: [
    { title: 'Información de la categoría', icon: 'tags', keys: ['nombre', 'descripcion'] },
  ],
  sucursales: [
    { title: 'Información general', icon: 'store', keys: ['nombre', 'codigo', 'telefono'] },
    {
      title: 'Ubicación',
      icon: 'search',
      keys: ['direccion', 'ciudad', 'estado', 'codigo_postal', 'latitud', 'longitud'],
    },
  ],
  clientes: [
    {
      title: 'Información personal',
      icon: 'user',
      keys: ['nombre', 'apellido', 'fecha_nacimiento'],
    },
    { title: 'Contacto', icon: mailIcon, keys: ['email', 'telefono'] },
    { title: 'Cuenta de acceso', icon: 'shield', keys: ['usuario_id'] },
  ],
};
export const looks: Record<CatalogName, Record<string, Look>> = {
  productos: {
    nombre: { icon: 'cake', placeholder: 'Ej. Pastel de tres leches', noun: 'el nombre' },
    categoria_id: { icon: 'tags', noun: 'la categoría' },
    descripcion: {
      icon: textIcon,
      placeholder: 'Sabor, tamaño o porciones',
      noun: 'la descripción',
    },
    precio: { icon: 'payment', placeholder: 'Ej. 125.50', noun: 'el precio' },
    codigo_barras: {
      icon: barcodeIcon,
      placeholder: 'Ej. 7501234567890',
      noun: 'el código de barras',
    },
  },
  categorias: {
    nombre: { icon: 'tags', placeholder: 'Ej. Pasteles', noun: 'el nombre' },
    descripcion: {
      icon: textIcon,
      placeholder: 'Qué productos agrupa',
      noun: 'la descripción',
    },
  },
  sucursales: {},
  clientes: {
    nombre: { icon: 'user', placeholder: 'Ej. María', noun: 'el nombre' },
    apellido: { icon: 'user', placeholder: 'Ej. García', noun: 'el apellido' },
    fecha_nacimiento: { icon: calendarIcon, noun: 'la fecha de nacimiento' },
    email: { icon: mailIcon, placeholder: 'Ej. maria@correo.com', noun: 'el correo electrónico' },
    telefono: { icon: phoneIcon, placeholder: 'Ej. 999 000 0000', noun: 'el teléfono' },
    usuario_id: {
      icon: 'shield',
      placeholder: 'Ej. 25',
      hint: 'Solo si el cliente ya tiene una cuenta. Puedes dejarlo vacío.',
      noun: 'el ID de la cuenta',
    },
  },
};

export const knownIssues: Record<string, KnownIssue> = {
  'La categoría no existe o está inactiva': {
    field: 'categoria_id',
    text: 'Esta categoría ya no está disponible. Selecciona otra.',
  },
  'No se pudo actualizar el producto por un conflicto de datos': {
    text: 'Un dato ya pertenece a otro producto. Comprueba el código de barras.',
  },
  'Ya existe una categoría con este nombre': {
    field: 'nombre',
    text: 'Ya existe una categoría con este nombre. Escribe otro.',
  },
  'El usuario asociado no existe.': {
    field: 'usuario_id',
    text: 'No existe una cuenta con este ID. Corrígelo o deja el campo vacío.',
  },
  'El usuario ya está asociado a otro cliente.': {
    field: 'usuario_id',
    text: 'Esta cuenta ya pertenece a otro cliente. Usa otra o deja el campo vacío.',
  },
};

export function priceIssue(value: string) {
  const text = value.trim();
  if (/^-/.test(text)) return 'El precio no puede ser negativo.';
  if (/,/.test(text)) return 'Quita las comas y usa punto para los decimales, por ejemplo 1250.50.';
  if (/[^\d.]/.test(text)) return 'Escribe solo números, sin signo de pesos ni espacios.';
  const [whole, decimals] = text.split('.');
  if (decimals?.length > 2) return 'Usa como máximo dos decimales, por ejemplo 125.50.';
  if (whole.length > 10) return 'El precio admite hasta diez dígitos enteros.';
  return 'Escribe el precio con este formato: 125.50.';
}
function emailIssue(value: string) {
  const [name, domain] = value.split('@');
  if (/\s/.test(value)) return 'El correo no puede llevar espacios.';
  if (!value.includes('@')) return 'Falta la arroba. Escríbelo como nombre@correo.com.';
  if (!name) return 'Falta el nombre antes de la arroba, por ejemplo nombre@correo.com.';
  if (!domain) return 'Falta el dominio después de la arroba, por ejemplo @correo.com.';
  if (!domain.includes('.')) return 'El dominio está incompleto. Falta una terminación como .com.';
  return 'Ingresa un correo electrónico válido, por ejemplo nombre@correo.com.';
}
function formatIssue(field: Field, value: string) {
  if (field.key === 'precio') return priceIssue(value);
  if (field.kind === 'email') return emailIssue(value);
  if (field.kind === 'integer') return 'Escribe solo números enteros, sin espacios ni signos.';
  if (field.kind === 'tel') {
    const wrong = [...new Set(value.match(/[^\d\s()+-]/g))].join(' ');
    return wrong
      ? `Quita «${wrong}». Usa números, espacios, guiones o paréntesis.`
      : 'El signo + solo puede ir al inicio del teléfono.';
  }
  return 'Revisa el formato de este dato.';
}

/** Textos que explican qué corregir. Las reglas siguen definidas en catalog-form.ts. */
export function fieldMessages(field: Field, noun: string, control: AbstractControl): FieldMessages {
  const format = () => formatIssue(field, String(control.value ?? ''));
  const length = () => String(control.value ?? '').length;
  return {
    required: () =>
      control.value
        ? `Ingresa ${noun}. No uses solo espacios.`
        : `${field.kind === 'select' ? 'Selecciona' : 'Ingresa'} ${noun}.`,
    minlength: () => `Usa al menos ${field.minLength} caracteres. Ahora tiene ${length()}.`,
    maxlength: () => `Usa como máximo ${field.maxLength} caracteres. Ahora tiene ${length()}.`,
    min: () => `Escribe un número igual o mayor que ${field.min}.`,
    future: 'La fecha no puede ser posterior a hoy.',
    pattern: format,
    email: format,
  };
}
