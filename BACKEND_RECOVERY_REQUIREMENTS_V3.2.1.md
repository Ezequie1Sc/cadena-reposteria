# Requisitos de Recuperación del Backend — Bloqueo Crítico sin `pid` (V3.2.1)

## Escenario Crítico Auditado
1. El cliente genera un `card_token` efímero y envía `POST /movil/pedidos/{oid}/pagos-nativos` con `Idempotency-Key` (UUID).
2. El backend FastAPI V3.6.0 posiblemente procesa el pago en Mercado Pago.
3. Se pierde la respuesta HTTP (timeout / pérdida de red) o la aplicación se cierra antes de recibir `pago_id` (`pid`).
4. Flutter conserva `oid` y `Idempotency-Key`, pero **no** conoce `pid` y **no puede persistir** `token` por restricciones de seguridad PCI.

## Limitación del Contrato Actual V3.6.0
- `POST /movil/pedidos/{oid}/pagos-nativos` exige `token` (`minLength: 16`, `writeOnly`).
- `GET /movil/pedidos/{oid}/pagos-nativos/{pid}` exige `{pid}` entero.
- No existe una consulta segura por `Idempotency-Key` o por último intento nativo del pedido `oid` que devuelva el `NativePayment` sin requerir `pid` ni reenviar `token`.

## Comportamiento Seguro Implementado en Flutter V3.2.1
- Al ocurrir timeout/red en `POST /movil/pedidos/{oid}/pagos-nativos`, `ApiPaymentGatewayAdapter` lanza `AppErrorType.ambiguousCommercial` (`code: 'native_payment_uncertain_without_pid'`).
- Se bloquean nuevos cobros (tanto nativos como Checkout Pro) sobre el pedido afectado.
- Nunca se inventa un token ni se reintenta automáticamente el `POST`.
- El cliente puede consultar el estado comercial en Mis pedidos (`GET /movil/pedidos/{oid}`).

## Requisito Propuesto para Backend V3.6.1+
Exponer un endpoint autenticado de solo lectura:
- `GET /movil/pedidos/{oid}/pagos-nativos?idempotency_key=<uuid>` (o `GET /movil/pedidos/{oid}/pagos-nativos/ultimo`) que devuelva el `NativePayment` asociado sin requerir `token`.
