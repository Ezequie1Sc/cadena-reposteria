import { Routes } from '@angular/router';
import { EmployeeLayout } from '../../layouts/employee-layout/employee-layout';
import { permit } from '../../core/auth/guards';

export const EMPLOYEE_ROUTES: Routes = [
  {
    path: '',
    component: EmployeeLayout,
    children: [
      { path: '', redirectTo: 'inicio', pathMatch: 'full' },
      {
        path: 'pos',
        canMatch: [permit('vender')],
        title: 'Punto de venta · DulceGestión',
        loadComponent: () => import('../store/register').then((m) => m.RegisterPage),
      },
      { path: 'point-of-sale', redirectTo: 'pos' },
      { path: 'dashboard', redirectTo: 'inicio' },

      { path: 'inicio', loadComponent: () => import('../store/home').then((m) => m.Home) },
      {
        path: 'cash',
        canMatch: [permit('operar_caja')],
        loadComponent: () => import('../store/cash').then((m) => m.Cash),
      },
      {
        path: 'orders',
        canMatch: [permit('gestionar_pedidos')],
        loadComponent: () => import('../store/orders').then((m) => m.Orders),
      },
      {
        path: 'deliveries',
        data: { courier: true },
        canMatch: [permit('repartir')],
        loadComponent: () => import('../store/orders').then((m) => m.Orders),
      },
      {
        path: 'payments',
        data: { resource: 'pagos' },
        canMatch: [permit('gestionar_pedidos')],
        loadComponent: () => import('../commerce/commerce').then((m) => m.CommercePage),
      },
      {
        path: 'sales',
        data: { resource: 'ventas' },
        canMatch: [permit('vender')],
        loadComponent: () => import('../commerce/commerce').then((m) => m.CommercePage),
      },
      {
        path: 'profile',
        title: 'Mi perfil · DulceGestión',
        loadComponent: () => import('./profile/pages/profile').then((m) => m.ProfilePage),
      },
      { path: '**', redirectTo: 'inicio' },
    ],
  },
];
