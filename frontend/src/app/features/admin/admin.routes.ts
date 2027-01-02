import { Routes } from '@angular/router';
import { AdminLayout } from '../../layouts/admin-layout/admin-layout';
import { operationalRoutes } from '../../core/config/operational-routes';

const catalog = () => import('./catalog/catalog').then((module) => module.CatalogPage);
export const ADMIN_ROUTES: Routes = [
  {
    path: '',
    component: AdminLayout,
    children: [
      { path: '', redirectTo: 'dashboard', pathMatch: 'full' },
      {
        path: 'dashboard',
        title: 'Resumen · DulceGestión',
        loadComponent: () => import('./dashboard/pages/dashboard').then((m) => m.DashboardPage),
      },
      {
        path: 'products',
        title: 'Productos · DulceGestión',
        data: { resource: 'productos' },
        loadComponent: catalog,
      },
      {
        path: 'categories',
        title: 'Categorías · DulceGestión',
        data: { resource: 'categorias' },
        loadComponent: catalog,
      },
      {
        path: 'branches',
        title: 'Sucursales · DulceGestión',
        data: { resource: 'sucursales' },
        loadChildren: () => import('./catalog/branch/branch.routes').then((m) => m.BRANCH_ROUTES),
      },
      {
        path: 'customers',
        title: 'Clientes · DulceGestión',
        data: { resource: 'clientes' },
        loadComponent: catalog,
      },
      {
        path: 'products/new',
        title: 'Nuevo producto · DulceGestión',
        loadComponent: () => import('../administration/product-entry').then((m) => m.ProductEntry),
      },
      {
        path: 'mercado-pago',
        title: 'Mercado Pago · DulceGestión',
        loadComponent: () => import('../administration/mercado-pago').then((m) => m.MercadoPagoPage),
      },
      {
        path: 'identity',
        title: 'Identidad empresarial · DulceGestión',
        loadComponent: () => import('../administration/company').then((m) => m.IdentityPage),
      },
      ...['employees', 'administrators'].map((path) => ({
        path,
        loadComponent: () => import('../staff/staff').then((m) => m.StaffPage),
      })),
      {
        path: 'profile',
        loadComponent: () => import('../employee/profile/pages/profile').then((m) => m.ProfilePage),
      },
      ...operationalRoutes(),
      { path: 'cash', loadComponent: () => import('../store/cash').then((m) => m.Cash) },
      {
        path: 'delivery',
        loadComponent: () => import('../store/policy').then((m) => m.PolicyPage),
      },
      {
        path: 'assignments',
        loadComponent: () => import('../store/policy').then((m) => m.AssignmentPage),
      },
      { path: 'audit', loadComponent: () => import('../store/audit').then((m) => m.Audit) },
      {
        path: 'mobile-orders',
        loadComponent: () => import('../store/orders').then((m) => m.Orders),
      },
      {
        path: 'reports',
        title: 'Reportes · DulceGestión',
        loadComponent: () => import('./reports/pages/reports').then((m) => m.ReportsPage),
      },
      { path: '**', redirectTo: 'dashboard' },
    ],
  },
];
