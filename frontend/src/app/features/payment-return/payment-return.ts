import { ChangeDetectionStrategy, Component, inject } from '@angular/core';
import { ActivatedRoute } from '@angular/router';
import {
  LucideCircleCheck,
  LucideClock,
  LucideDynamicIcon,
  LucideSmartphone,
  LucideTriangleExclamationPoint,
} from '@lucide/angular';
import { DulceMascotComponent } from '../../shared/components/mascot/dulce-mascot';
import { MOBILE_RETURN } from './mobile-return.config';
import type { PaymentReturnState } from './payment-return.routes';

const messages = {
  success: {
    icon: LucideCircleCheck,
    label: 'Verificación en curso',
    title: '¡Gracias por tu compra!',
    description: 'Estamos verificando el estado de tu pago.',
  },
  rejected: {
    icon: LucideTriangleExclamationPoint,
    label: 'Revisa tu pedido',
    title: 'No pudimos completar tu pago',
    description:
      'Regresa a DulceGestión para consultar el estado de tu pedido y las opciones disponibles.',
  },
  pending: {
    icon: LucideClock,
    label: 'Verificación pendiente',
    title: 'Tu pago está en procesamiento',
    description: 'Regresa a DulceGestión para consultar el estado actualizado de tu pedido.',
  },
} as const;

@Component({
  selector: 'dg-payment-return',
  imports: [DulceMascotComponent, LucideDynamicIcon],
  templateUrl: './payment-return.html',
  styleUrl: './payment-return.css',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class PaymentReturnPage {
  // Router-owned data keeps the message independent of query and matrix parameters.
  protected readonly state = inject(ActivatedRoute).snapshot.data['state'] as PaymentReturnState;
  protected readonly message = messages[this.state];
  protected readonly appLink = MOBILE_RETURN.appLink;
  protected readonly phone = LucideSmartphone;
}
