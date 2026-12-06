import { Routes } from '@angular/router';

export const PAYMENT_RETURN_ROUTES: Routes = ['exitoso', 'rechazado', 'pendiente'].map((path) => ({
  path,
  pathMatch: 'full',
  title: 'Retorno de pago · DulceGestión',
  loadComponent: () => import('./payment-return').then((m) => m.PaymentReturnPage),
}));
