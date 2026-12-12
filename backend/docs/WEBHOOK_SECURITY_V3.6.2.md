# Seguridad de Webhooks — V3.6.2

## Endpoints independientes
- **Checkout Pro:** `POST /webhooks/mercado-pago` — resuelve exclusivamente el perfil `CHECKOUT_PRO` y su secreto `MP_PRO_WEBHOOK_SECRET` (o legacy `MERCADO_PAGO_WEBHOOK_SECRET`).
- **Checkout API:** `POST /webhooks/mercado-pago/checkout-api` — resuelve exclusivamente el perfil `CHECKOUT_API` y su secreto `MP_NATIVE_WEBHOOK_SECRET` (evento `Order`).

## Controles verificados
- Eliminado por completo el fallback implícito `secret or settings.mercado_pago_webhook_secret` en `mercado_pago.verify_signature()`.
- Una firma ausente, vacía o perteneciente a la otra integración es rechazada con `HTTP 401`.
- Comparación en tiempo constante (`hmac.compare_digest`), ventana anti-replay de `300 s`, validación de formato de `data.id` y `x-request-id`.
- Nunca se confía en el payload del webhook: tras validar HMAC, se consulta `GET /v1/orders/{id}` o `GET /v1/payments/{id}` con el `Access Token` del perfil correspondiente.
- Se valida producto esperado (`CHECKOUT_PRO` vs `CHECKOUT_API`), `collector_id`, `application_id`, moneda `MXN`, importe, referencia interna, idempotencia y eventos fuera de orden.
- La conciliación vía webhook permanece operativa incluso cuando la creación de nuevos pagos está suspendida (`MERCADO_PAGO_ENABLED=false` o `MERCADO_PAGO_NATIVE_PAYMENTS_ENABLED=false`).
