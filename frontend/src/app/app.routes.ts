import { Routes } from '@angular/router';
import { guestOnly, requireRole } from './core/auth/guards';

export const routes: Routes = [
  {
    path: 'pago',
    loadChildren: () =>
      import('./features/payment-return/payment-return.routes').then((m) => m.PAYMENT_RETURN_ROUTES),
  },
  ...['activar', 'restablecer'].map((path) => ({
    path,
    canMatch: [guestOnly],
    loadComponent: () => import('./features/auth/access').then((m) => m.AccessPage),
  })),
  { path: '', pathMatch: 'full', redirectTo: 'login' },
  {
    path: 'login',
    canMatch: [guestOnly],
    loadComponent: () => import('./features/auth/login/login').then((m) => m.LoginPage),
  },
  {
    path: 'admin',
    canMatch: [requireRole(1)],
    loadChildren: () => import('./features/admin/admin.routes').then((m) => m.ADMIN_ROUTES),
  },
  {
    path: 'employee',
    canMatch: [requireRole(2)],
    loadChildren: () =>
      import('./features/employee/employee.routes').then((m) => m.EMPLOYEE_ROUTES),
  },
  {
    path: 'empleado',
    canMatch: [requireRole(2)],
    loadChildren: () =>
      import('./features/employee/employee.routes').then((m) => m.EMPLOYEE_ROUTES),
  },
  { path: '**', redirectTo: 'login' },
];
