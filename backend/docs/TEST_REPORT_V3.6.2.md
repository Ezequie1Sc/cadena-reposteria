# Informe de Pruebas — DulceGestión Backend V3.6.2 (Security Hardened)

## Entorno ejecutado
- Rama: `feat/backend-v3.6.2-multi-application-payments` (commit base `1b84c76`).
- Python: `.venv` local.
- PostgreSQL: **18.6 aislado** (`127.0.0.1:56454`, bases desechables `reposteria_audit_test` y `migration_verify_db`, autenticación `scram-sha-256`, detenido y eliminado al finalizar).
- Sin credenciales ni `DATABASE_URL` de producción. Mercado Pago sustituido por mocks verificables.

## Resultados reales (Fase 3 — Certificación)

| Ejecución | Casos | Aprobadas | Fallidas | Errores | Omitidas | Duración | JUnit XML |
|---|---:|---:|---:|---:|---:|---:|---|
| Suite dirigida Fase 3 PostgreSQL (endurecimiento, multi-app, procedencia cartera, órdenes) | 73 | 73 | 0 | 0 | 0 | 43.78 s | `docs/TEST_REPORT_V3.6.2-phase3-targeted-junit.xml` |
| **Suite completa Fase 3 PostgreSQL aislado** | **1,899** | **1,899** | **0** | **0** | **0** | **343.33 s** | `docs/TEST_REPORT_V3.6.2-phase3-junit.xml` |

- **Evolución de la suite:** V3.6.1 (`1,883`) -> V3.6.2 Fase 2 (`1,893`) -> **V3.6.2 Fase 3 (`1,899`)** (`+16` casos nuevos sobre V3.6.1, `0` fallos, `0` errores, `0` omisiones).

## Auditorías locales
- `python -m pip check`: sin dependencias rotas.
- `python -m pip_audit -r requirements.txt -r requirements-dev.txt`: `No known vulnerabilities found`.
- `git diff --check`: limpio (`0` incidencias).
- Alembic head: `d36000200001` (validado `upgrade -> downgrade -> upgrade head` sobre PostgreSQL 18.6).
- OpenAPI V3.6.2: `139` rutas, `180` operaciones HTTP, versión `3.6.2`, estructuralmente idéntico a V3.6.1 en `paths` y `components`.
- Health check `/health`: HTTP `200`.

## Limitaciones
- Homologación externa de Mercado Pago, 3DS 2.0 Android y pruebas con tarjetas reales continúan pendientes.
