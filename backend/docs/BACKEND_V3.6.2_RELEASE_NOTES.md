# DulceGestión Backend V3.6.2 — Release Notes

## Resumen

**Versión:** `3.6.2` (base `3.6.1`, commit `1b84c76`, migración Alembic `d36000200001`, `1,899` pruebas aprobadas sobre PostgreSQL 18.6 aislado).

La versión V3.6.2 completa el aislamiento financiero multiaplicación para operar **Checkout Pro (`DulceGestion-Dev`)** y **Checkout API Orders (`DulceGestion-Native`)** desde un único backend FastAPI, una única base de datos PostgreSQL y un único repositorio, utilizando perfiles de configuración independientes, tipados e inmutables.

## Cambios principales

1. **Perfiles financieros tipados e inmutables (`app/core/payment_profiles.py`):**
   - `PaymentProfile` congelado (`ConfigDict(frozen=True)`) con secretos encapsulados en `SecretStr` (`repr=False`).
   - `PaymentProfileRegistry` sin estado global mutable para resolver perfiles por producto (`CHECKOUT_PRO` / `CHECKOUT_API`).
2. **Separación estricta de credenciales (`app/core/config.py`):**
   - Checkout Pro soporta `MP_PRO_*` y mantiene compatibilidad hacia atrás con `MERCADO_PAGO_*` únicamente cuando no existe un perfil `MP_PRO_*` parcial.
   - Checkout API exige exclusivamente `MP_NATIVE_*` (**cero herencia** de Checkout Pro ni variables históricas).
   - Se permite compartir `collector_id` (misma cuenta vendedora), pero se rechazan `application_id` duplicados y `webhook_secret` compartidos.
3. **Aislamiento HTTP y seguridad de webhooks (`mercado_pago.py`, `mp_orders.py`, `checkout_routes.py`, `native_routes.py`):**
   - `mercado_pago.request()` exige un `PaymentProfile` explícito (sin lectura global de `settings.mercado_pago_access_token`).
   - `mercado_pago.verify_signature()` exige `secret` explícito no vacío (eliminado el fallback `secret or settings.mercado_pago_webhook_secret`).
4. **Separación de creación y conciliación (`checkout.py`, `checkout_routes.py`):**
   - Suspender creación (`MERCADO_PAGO_ENABLED=false` o `MERCADO_PAGO_NATIVE_PAYMENTS_ENABLED=false`) ya no impide procesar webhooks ni conciliar operaciones existentes.
5. **Persistencia de contexto financiero en ambos productos:**
   - Todos los nuevos intentos (Checkout Pro y Checkout API) persisten `solicitud_orden.contexto` (`comercio`, `aplicacion`, `ambiente`) antes de la llamada externa.
6. **QA Allowlist controlada por servidor:**
   - `MERCADO_PAGO_NATIVE_QA_RESTRICTED` y `MERCADO_PAGO_NATIVE_QA_ALLOWLIST` restringen capacidades y creación nativa a IDs de usuario autenticados sin bloquear conciliación ni recuperación.

## Estado de homologación

- **Homologación financiera externa: PENDIENTE.**
- `ANDROID_ORDERS_VALIDATED = False` y `CUSTOMERS_CARDS_VALIDATED = False` se conservan intactos.
- Los pagos nativos y tarjetas guardadas permanecen deshabilitados en producción hasta completar homologación externa y autorización explícita.
