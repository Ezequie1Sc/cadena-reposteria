# Guía de Homologación Aislada — V3.6.2

> **Estado actual:** Homologación financiera externa **PENDIENTE**. No habilitar pagos nativos ni tarjetas guardadas en producción hasta completar esta validación.

## Entorno aislado requerido
1. Servicio temporal en Render (`APP_ENV=staging`, `MERCADO_PAGO_ENVIRONMENT=test`, `MERCADO_PAGO_HOMOLOGACION=true`) conectado a una base PostgreSQL dedicada y vacía (nunca Supabase de producción).
2. Credenciales de **Prueba** de `DulceGestion-Native` cargadas en `MP_NATIVE_*`.
3. QA Allowlist activa (`MERCADO_PAGO_NATIVE_QA_RESTRICTED=true`, `MERCADO_PAGO_NATIVE_QA_ALLOWLIST=[<ids_qa>]`).
4. Webhook del evento `Order` configurado hacia `https://<staging>/webhooks/mercado-pago/checkout-api`.
5. Cuentas de prueba (vendedor y comprador) y tarjetas de prueba oficiales de Mercado Pago México (cero datos reales).

## Matriz de verificación externa pendiente
- Tokenización Android Core Methods con `MP_NATIVE_PUBLIC_KEY`.
- Pago con tarjeta nueva (`POST /movil/pedidos/{oid}/pagos-nativos`) y conciliación vía webhook `Order`.
- Alta de tarjeta (`POST /movil/cartera/tarjetas`), listado, predeterminada, pago con tarjeta guardada y eliminación.
- Recuperación tras timeout/cierre de app (`GET .../recuperacion`).
- Flujo 3DS 2.0 (`action_required` / `pending_challenge`) en Android.
- Medición de calidad en Mercado Pago Developers antes de autorizar el levantamiento de `ANDROID_ORDERS_VALIDATED` y `CUSTOMERS_CARDS_VALIDATED`.
