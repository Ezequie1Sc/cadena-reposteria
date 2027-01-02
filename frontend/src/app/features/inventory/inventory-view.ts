import type { KnownIssue } from '../../shared/ui/forms/server-issues';
import { Inventory, Operation, isLowStock, stockLabel } from './inventory.models';

const limit = 2147483647;
const count = new Intl.NumberFormat('es-MX');
export const units = (value: number) =>
  count.format(value) + (Math.abs(value) === 1 ? ' unidad' : ' unidades');

export const stockTone = (item: Inventory) =>
  item.cantidad === 0 ? 'negative' : isLowStock(item) ? 'warning' : 'positive';
export const badge = (item: Inventory) =>
  ({ tone: stockTone(item), text: stockLabel(item) }) as const;

interface ActionView {
  summary: string;
  /** Nombre del dato en la API. */
  amount: 'cantidad' | 'cantidad_final' | 'stock_minimo';
  label: string;
  hint: string;
  review: string;
  reason?: string;
}
export const actionViews: Record<Operation, ActionView> = {
  alta: {
    summary: 'Asigna un producto a una sucursal. Comenzará sin existencias.',
    amount: 'stock_minimo',
    label: 'Stock mínimo',
    hint: 'Con esta cantidad o menos se marcará stock bajo.',
    review: 'Revisar inventario',
  },
  minimo: {
    summary: 'Define cuándo se marca el producto con stock bajo.',
    amount: 'stock_minimo',
    label: 'Stock mínimo',
    hint: 'Con esta cantidad o menos se marcará stock bajo.',
    review: 'Revisar cambio',
  },
  entradas: {
    summary: 'Suma unidades recibidas a las existencias.',
    amount: 'cantidad',
    label: 'Cantidad',
    hint: 'Unidades que llegaron a la sucursal.',
    review: 'Revisar operación',
    reason: 'Ej. Pedido del proveedor',
  },
  salidas: {
    summary: 'Resta unidades de las existencias.',
    amount: 'cantidad',
    label: 'Cantidad',
    hint: 'Unidades que salen de la sucursal.',
    review: 'Revisar operación',
    reason: 'Ej. Producto dañado',
  },
  ajustes: {
    summary: 'Corrige las existencias con el resultado de un conteo.',
    amount: 'cantidad_final',
    label: 'Existencia final',
    hint: 'Total de unidades contadas, no la diferencia.',
    review: 'Revisar operación',
    reason: 'Ej. Conteo físico de cierre',
  },
  traspasos: {
    summary: 'Mueve unidades a otra sucursal.',
    amount: 'cantidad',
    label: 'Cantidad',
    hint: 'Unidades que se enviarán.',
    review: 'Revisar operación',
    reason: 'Ej. Reposición para el fin de semana',
  },
};

/** Explica por qué validQuantity rechazó el valor. La regla sigue en inventory.models.ts. */
export function quantityIssue(action: Operation, value: number | null, available: number) {
  if (value === null)
    return `Escribe ${action === 'ajustes' ? 'la existencia final' : actionViews[action].amount === 'cantidad' ? 'la cantidad' : 'el stock mínimo'} con números.`;
  if (!Number.isInteger(value)) return 'Usa un número entero, sin decimales.';
  if (value < 0) return 'El número no puede ser negativo.';
  if (value > limit) return `El máximo permitido es ${count.format(limit)}.`;
  if (action === 'ajustes') return `Ya hay ${units(available)}. Escribe un total diferente.`;
  if ((action === 'salidas' || action === 'traspasos') && !available)
    return 'No hay existencias disponibles. Registra primero una entrada.';
  if (value === 0) return 'Escribe al menos 1 unidad.';
  if (action === 'entradas')
    return `Las existencias superarían el máximo. Puedes agregar hasta ${units(limit - available)}.`;
  return `Solo hay ${units(available)}. Reduce la cantidad.`;
}

const short =
  'Las existencias cambiaron y ya no alcanzan. Actualiza el inventario o reduce la cantidad.';
/** Rechazos conocidos del servidor y el campo que los corrige. */
export function knownIssues(action: Operation): Record<string, KnownIssue> {
  const amount = actionViews[action].amount;
  const branch = action === 'traspasos' ? 'sucursal_destino_id' : 'sucursal_id';
  return {
    'El inventario ya existe para esta sucursal': {
      field: 'producto_id',
      text: 'Este producto ya tiene inventario en la sucursal. Elige otro o cambia de sucursal.',
    },
    'Producto no encontrado': {
      field: 'producto_id',
      text: 'Este producto ya no existe. Elige otro.',
    },
    'El producto está inactivo': {
      field: 'producto_id',
      text: 'Este producto está inactivo. Reactívalo o elige otro.',
    },
    'Sucursal no encontrada': { field: branch, text: 'Esta sucursal ya no existe. Elige otra.' },
    'La sucursal está inactiva': {
      field: branch,
      text: 'La sucursal está inactiva. Reactívala o elige otra.',
    },
    'La sucursal destino debe ser diferente': {
      field: branch,
      text: 'Elige una sucursal distinta de la de origen.',
    },
    'No existe inventario del producto en la sucursal destino': {
      field: branch,
      text: 'Esta sucursal aún no tiene inventario del producto. Créalo primero o elige otra.',
    },
    'Existencias insuficientes': { field: amount, text: short },
    'Existencias insuficientes para el traspaso': { field: amount, text: short },
    'Existencias fuera de rango': {
      field: amount,
      text: 'Las existencias superarían el máximo permitido. Reduce la cantidad.',
    },
    'Existencias de destino fuera de rango': {
      field: amount,
      text: 'El destino superaría el máximo permitido. Reduce la cantidad.',
    },
    'El movimiento debe modificar las existencias': {
      field: amount,
      text: 'Las existencias ya tienen ese valor. Escribe uno diferente.',
    },
  };
}
export const fieldNames = {
  sucursal_id: 'la sucursal',
  sucursal_destino_id: 'la sucursal de destino',
  producto_id: 'el producto',
  cantidad: 'la cantidad',
  cantidad_final: 'la existencia final',
  stock_minimo: 'el stock mínimo',
  motivo: 'el motivo',
};
