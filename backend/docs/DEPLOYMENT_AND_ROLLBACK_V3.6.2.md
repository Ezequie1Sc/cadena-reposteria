# Plan de Despliegue y Rollback — DulceGestión Backend V3.6.2

## Secuencia de despliegue seguro
1. Verificar que Checkout Pro opera normalmente en producción con sus variables actuales (`MERCADO_PAGO_*`).
2. Desplegar Backend V3.6.2 manteniendo `MERCADO_PAGO_NATIVE_PAYMENTS_ENABLED=false`, `MERCADO_PAGO_SAVED_CARDS_ENABLED=false` y `MERCADO_PAGO_HOMOLOGACION=false`.
3. Ejecutar la migración aditiva no destructiva `alembic upgrade head` (`d36000200001`) en la ventana autorizada (sin backfill; preserva carteras históricas con `aplicacion = NULL`).
4. Verificar `GET /health` (`HTTP 200`), contrato OpenAPI (`139` rutas / `180` operaciones) y regresión de Checkout Pro.
5. Opcionalmente migrar Checkout Pro a `MP_PRO_*` (retirando las variables legacy de Pro al mismo tiempo para evitar mezcla parcial).
6. Ejecutar homologación aislada en staging con `MP_NATIVE_*` y Flutter V3.2.2.
7. Solo tras homologación externa y autorización explícita habilitar capacidades nativas en producción.

## Condiciones de Rollback seguro
- **Escenario A (sin operaciones iniciadas con `MP_NATIVE_*` en producción):** Rollback inmediato a V3.6.1 conservando las variables `MERCADO_PAGO_*` de Checkout Pro.
- **Escenario B (ya existen operaciones iniciadas con `MP_NATIVE_*`):** **NO hacer rollback a V3.6.1**, ya que V3.6.1 no conoce las variables `MP_NATIVE_*` y no podría conciliar ni recuperar dichas órdenes. En su lugar, suspender creación (`MERCADO_PAGO_NATIVE_PAYMENTS_ENABLED=false`, `MERCADO_PAGO_SAVED_CARDS_ENABLED=false`) manteniendo V3.6.2 desplegado para que webhooks y recuperación continúen operando.
