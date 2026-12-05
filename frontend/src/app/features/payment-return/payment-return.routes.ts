import { Routes } from '@angular/router';

const returns = {
  exitoso: 'success',
  rechazado: 'rejected',
  pendiente: 'pending',
} as const;

export type PaymentReturnState = (typeof returns)[keyof typeof returns];

export const PAYMENT_RETURN_ROUTES: Routes = Object.entries(returns).map(([path, state]) => ({
  path,
  pathMatch: 'full',
  title: 'Retorno de pago · DulceGestión',
  data: { state },
  loadComponent: () => import('./payment-return').then((m) => m.PaymentReturnPage),
}));
