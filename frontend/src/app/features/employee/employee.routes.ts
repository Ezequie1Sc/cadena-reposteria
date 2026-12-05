
import { inject } from '@angular/core';
import { Routes } from '@angular/router';
import { EmployeeLayout } from '../../layouts/employee-layout/employee-layout';
import { permit } from '../../core/auth/guards';
import { AuthService } from '../../core/auth/auth';

const employeeHome = () => inject(AuthService).home;

export const EMPLOYEE_ROUTES: Routes = [
  {
    path: '',
    component: EmployeeLayout,
    children: [
      {
        path: '',
        redirectTo: employeeHome,
        pathMatch: 'full',
      },
      {
        path: 'pos',
        canMatch: [permit('vender')],
        title: 'Punto de venta · DulceGestión',
        loadComponent: () =>
          import('../store/register').then((m) => m.RegisterPage),
      },
      {
        path: 'point-of-sale',
        redirectTo: 'pos',
        pathMatch: 'full',
      },
      {
        path: 'dashboard',
        redirectTo: employeeHome,
        pathMatch: 'full',
      },
      {
        path: 'inicio',
        redirectTo: employeeHome,
        pathMatch: 'full',
      },
      {
        path: 'cash',
        canMatch: [permit('operar_caja')],
        title: 'Mi caja · DulceGestión',
        loadComponent: () =>
          import('../store/cash').then((m) => m.Cash),
      },
      {
        path: 'orders',
        canMatch: [permit('gestionar_pedidos')],
        title: 'Pedidos · DulceGestión',
        loadComponent: () =>
          import('../store/orders').then((m) => m.Orders),
      },
      {
        path: 'deliveries',
        data: { courier: true },
        canMatch: [permit('repartir')],
        title: 'Mis entregas · DulceGestión',
        loadComponent: () =>
          import('../store/orders').then((m) => m.Orders),
      },
      {
        path: 'payments',
        data: { resource: 'pagos' },
        canMatch: [permit('gestionar_pedidos')],
        title: 'Verificar pagos · DulceGestión',
        loadComponent: () =>
          import('../commerce/commerce').then((m) => m.CommercePage),
      },
      {
        path: 'sales',
        data: { resource: 'ventas' },
        canMatch: [permit('vender')],
        title: 'Mis ventas · DulceGestión',
        loadComponent: () =>
          import('../commerce/commerce').then((m) => m.CommercePage),
      },
      {
        path: 'profile',
        title: 'Mi perfil · DulceGestión',
        loadComponent: () =>
          import('./profile/pages/profile').then((m) => m.ProfilePage),
      },
      {
        path: '**',
        redirectTo: employeeHome,
      },
    ],
  },
];
