# Certificación Técnica Local — DulceGestión Backend V3.6.2 (Security Hardened)

## Dictamen técnico
- **Estado de certificación local:** **APROBADO PARA REVISIÓN Y AUTORIZACIÓN DE PUBLICACIÓN** (condicionado a migración controlada `d36000200001` y homologación financiera externa antes de habilitar capacidades nativas).
- **Estado de homologación externa:** **PENDIENTE** (`ANDROID_ORDERS_VALIDATED = False`, `CUSTOMERS_CARDS_VALIDATED = False`).

## Controles certificados
1. Aislamiento de credenciales `MP_PRO_*` (con compatibilidad histórica `MERCADO_PAGO_*`) y `MP_NATIVE_*` (cero herencia).
2. Procedencia de aplicación persistida en `gestion_interna.carteras_mp.aplicacion` (`d36000200001`) con bloqueo seguro (`409`) para carteras históricas (`NULL`) o de otra aplicación.
3. Redacción de secretos verificada empíricamente en `repr`, `str`, `model_dump`, `model_dump_json`, `ValidationError.errors()` y `ValidationError.json()`.
4. Webhooks aislados sin fallback implícito y conciliación operativa con creación deshabilitada.
5. QA Allowlist aplicada en capacidades, cotizaciones (`mobile/service.py`) y endpoints de creación sin bloquear recuperación ni conciliación.
6. OpenAPI V3.6.2 100% compatible estructuralmente con V3.6.1 (`139` rutas, `180` operaciones HTTP).
7. Dependencias limpias (`pip check` y `pip-audit`: 0 vulnerabilidades conocidas).
