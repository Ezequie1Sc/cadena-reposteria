
export interface NavItem {
  path: string;
  label: string;
  icon: string;
  permission?: import('../auth/permissions').Permission;
}

export const ADMIN_GROUPS: { label: string; items: NavItem[] }[] = [
  {
    label: 'Supervisión',
    items: [
      { path: 'dashboard', label: 'Resumen', icon: 'dashboard' },
      { path: 'reports', label: 'Reportes', icon: 'chart' },
    ],
  },
  {
    label: 'Operación',
    items: [
      { path: 'cash', label: 'Cajas', icon: 'pos' },
      { path: 'mobile-orders', label: 'Operación de pedidos', icon: 'orders' },
      { path: 'delivery', label: 'Cobertura y tarifas', icon: 'store' },
      { path: 'assignments', label: 'Asignación de catálogo', icon: 'stock' },
      { path: 'audit', label: 'Auditoría', icon: 'shield' },
      { path: 'orders', label: 'Pedidos', icon: 'orders' },
      { path: 'sales', label: 'Ventas', icon: 'sales' },
      { path: 'payments', label: 'Pagos', icon: 'payment' },
      { path: 'tickets', label: 'Tickets', icon: 'ticket' },
      { path: 'invoices', label: 'Facturas', icon: 'invoice' },
    ],
  },
  {
    label: 'Catálogo y existencias',
    items: [
      { path: 'products', label: 'Productos', icon: 'cake' },
      { path: 'categories', label: 'Categorías', icon: 'tags' },
      { path: 'inventory', label: 'Inventario', icon: 'stock' },
    ],
  },
  {
    label: 'Organización',
    items: [
      { path: 'branches', label: 'Sucursales', icon: 'store' },
      { path: 'administrators', label: 'Administradores', icon: 'shield' },
      { path: 'employees', label: 'Empleados', icon: 'staff' },
      { path: 'customers', label: 'Clientes', icon: 'contacts' },
    ],
  },
  {
    label: 'Configuración',
    items: [
      { path: 'profile', label: 'Mi perfil', icon: 'user' },
      { path: 'identity', label: 'Identidad empresarial', icon: 'store' },
      { path: 'mercado-pago', label: 'Mercado Pago', icon: 'payment' },
    ],
  },
];

export const ADMIN_NAV = ADMIN_GROUPS.flatMap((group) => group.items);

export const EMPLOYEE_NAV: NavItem[] = [
  {
    path: 'pos',
    label: 'Punto de venta',
    icon: 'pos',
    permission: 'vender',
  },
  {
    path: 'cash',
    label: 'Mi caja',
    icon: 'payment',
    permission: 'operar_caja',
  },
  {
    path: 'orders',
    label: 'Pedidos',
    icon: 'orders',
    permission: 'gestionar_pedidos',
  },
  {
    path: 'payments',
    label: 'Verificar pagos',
    icon: 'payment',
    permission: 'gestionar_pedidos',
  },
  {
    path: 'deliveries',
    label: 'Mis entregas',
    icon: 'store',
    permission: 'repartir',
  },
  {
    path: 'sales',
    label: 'Mis ventas',
    icon: 'sales',
    permission: 'vender',
  },
  {
    path: 'profile',
    label: 'Mi perfil',
    icon: 'user',
  },
];
