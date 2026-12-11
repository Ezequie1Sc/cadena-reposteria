# Estados del pago

El pago nativo reutiliza el estado financiero de pagos, el estado comercial de pedidos y el estado de la reserva de venta. Checkout Pro conserva sus ocho campos y su catálogo de acciones.

| Acción nativa | Comportamiento |
|---|---|
| CONSULTAR | Consultar el recurso GET del intento identificado. Conservar el UUID original. |
| FINALIZAR | Detener el sondeo y leer estado, estado_pedido y estado_reserva. Un rechazo también puede finalizar un intento. |
| REVISION | Mostrar conciliación pendiente. Suspender todo nuevo cobro del pedido. |

Un cobro aprobado con reserva vencida puede cumplirse mediante la recuperación transaccional V3.5.1. Cuando el pedido ya no admite cumplimiento, permanece la incidencia financiera. La única venta, el ticket y el movimiento de inventario dependen de la aplicación transaccional del evento verificado. El estado de la cartera se consulta de forma independiente.
