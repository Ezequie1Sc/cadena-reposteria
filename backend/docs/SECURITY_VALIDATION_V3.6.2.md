# Validación de Seguridad Financiera — DulceGestión Backend V3.6.2

## Controles verificados localmente
- **Aislamiento de credenciales:** Checkout Pro (`MP_PRO_*` o legacy `MERCADO_PAGO_*`) y Checkout API (`MP_NATIVE_*` exclusivo, cero herencia).
- **Redacción de secretos:** Todos los secretos en `SecretStr` (`repr=False`) y `hide_input_in_errors=True`; pruebas verifican ausencia de secretos en `repr`, `str`, `ValidationError` y logs.
- **Webhooks HMAC:** Eliminado el fallback implícito; rechazo de firma vacía, expirada o perteneciente a la otra integración.
- **QA Allowlist en servidor:** Controlada por `actor.id` autenticado en servidor; ignora headers o parámetros del cliente; bloquea tanto `/capacidades` como endpoints de creación.
- **Límite de cuerpo y validación estricta:** `NativeBodyLimit` (JSON ≤ 4096 B), `StrictModel` (campos extra prohibidos), sin PAN ni CVV en backend.
- **IDOR / Propiedad:** Todas las rutas de pedidos, pagos y cartera validan `own_customer(db, actor)`.
- **Dependencias:** `pip check` limpio (sin conflictos).

## Declaración de alcance
- Esta validación **no** constituye certificación PCI DSS ni homologación oficial de Mercado Pago.
- No se ejecutaron cobros reales ni pruebas contra entornos productivos.
