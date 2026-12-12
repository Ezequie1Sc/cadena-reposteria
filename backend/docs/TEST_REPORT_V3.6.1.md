# Informe de pruebas Backend V3.6.1

## Entorno ejecutado

- Rama: `feat/backend-v3.6.1-native-payment-recovery`
- Commit al iniciar: `54a692d631f6e8b84d6173d7a69bb0d6aa7f0858`
- Python del entorno: `.venv` local.
- Pruebas con `APP_ENV=test`.
- `DATABASE_URL` sustituida por el fixture de pruebas en `127.0.0.1:1/disabled_test_database`.
- Ninguna prueba usó credenciales ni `DATABASE_URL` de producción.
- Mercado Pago fue sustituido por respuestas sintéticas controladas.

## Resultados reales

| Ejecución | Casos | Aprobadas | Fallidas | Errores | Omitidas | Duración |
|---|---:|---:|---:|---:|---:|---:|
| Suite específica nativos, cartera y concurrencia sin PostgreSQL optado | 66 | 27 | 0 | 0 | 39 | 15.18 s |
| Suite completa PostgreSQL aislado | 1,883 | 1,883 | 0 | 0 | 0 | 270.516 s |
| Suite específica PostgreSQL aislado | 86 | 86 | 0 | 0 | 0 | 70.69 s |

El reporte JUnit de la suite completa es `docs/TEST_REPORT_V3.6.1-junit.xml`.
El reporte JUnit específico PostgreSQL es `docs/TEST_REPORT_V3.6.1-postgres-targeted-junit.xml`.

La ejecución final creó PostgreSQL 18.6 en `127.0.0.1:56451`, base desechable
`reposteria_audit_test`, autenticación SCRAM temporal y variables exclusivas del
proceso de pruebas. No se reutilizó el clúster existente ni se usó Supabase de producción.
Las 101 omisiones de una ejecución previa quedaron superadas por la ejecución PostgreSQL final.

## Pruebas específicas verificadas

El lote específico pasó en estas áreas:

- capacidades dinámicas;
- configuración de homologación aislada;
- autorización y cuerpo financiero;
- recuperación nativa;
- alta y recuperación de cartera;
- exclusión de métodos;
- webhook y conciliación simulada.

## Auditorías locales

- `pip check`: sin dependencias incompatibles.
- `pip-audit`: sin vulnerabilidades conocidas en las dependencias auditadas.
- `git diff --check`: sin errores de whitespace.
- Alembic head confirmado: `d36000100001`.
- Uvicorn local: `/health` respondió HTTP 200.
- OpenAPI habilitado: 139 rutas y 180 operaciones HTTP.
- OpenAPI deshabilitado: 131 rutas y 170 operaciones HTTP.
- OpenAPI habilitado conserva todas las operaciones y esquemas presentes en V3.6.0.
- OpenAPI V3.6.1 exportado: `docs/DulceGestion-Backend-V3.6.1-OpenAPI.json`.
- Versión anunciada por la aplicación: `3.6.1`.

## Bloqueos pendientes

- No se realizó homologación Android ni 3DS.
- No se realizó homologación externa de Mercado Pago.
- No se usaron tarjetas reales ni se efectuaron cargos.
- No se modificaron Render, Supabase de producción ni otras credenciales externas.
