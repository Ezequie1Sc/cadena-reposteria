export const permissions = {
  vender: 'Vender',
  operar_caja: 'Operar caja',
  gestionar_pedidos: 'Gestionar pedidos',
  repartir: 'Repartir',
} as const;
export type Permission = keyof typeof permissions;
export const keys = Object.keys(permissions) as Permission[];
