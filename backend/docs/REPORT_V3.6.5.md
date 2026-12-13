# Backend V3.6.5 · Financial Profile Recovery & 3D Secure Integration

## Entrega local

Rama feat/backend-v3.6.5-financial-profile-recovery desde 3f0dba0d61d162040889c0fe20e5eef6f34d64b4 (V3.6.4). Respaldo git archive de los archivos versionados del backend, verificado con ZipFile.testzip y SHA-256 en .dg-recovery/v365/base.zip. Huella bc21dcd93b5399d4f59249bdc03cdddbb290af5741b0583eace245a778d9276c. El respaldo y los registros locales quedan fuera del paquete.

## Cambios por archivo

- app/core/payment_profiles.py valida la identidad de prueba en Staging. app/modules/payments/financial_keys.py exige el contexto del perfil corregido.
- app/modules/payments/profile_recovery.py incorpora recuperación supervisada y trazabilidad por operación en historial_comercial. app/modules/payments/checkout.py aplica la vinculación en consultas, comprobación histórica, reintentos y eventos. Se conservan diario, claves, contexto, deduplicación y reglas de inventario. Sin cambio de esquema.
- app/modules/payments/native_routes.py incorpora recuperación de alta, reapertura controlada, estado de capacidad y acceso autenticado al desafío. app/modules/payments/three_ds.py verifica identidad de transacción, URL y vigencia. app/modules/payments/mercado_pago.py limita los diagnósticos a familia, HTTP y categorías permitidas.
- app/main.py, docs/openapi.json y docs/DulceGestion-Backend-V3.6.5-OpenAPI.json actualizan versión y contrato. 143 rutas y 184 operaciones con administración habilitada.
- tests/administracion/test_profile_recovery.py, tests/test_365_challenge.py y tests/test_native_capabilities.py cubren la transición y el contrato.
- .gitignore incluye las excepciones de documentación para este informe, [contrato Flutter](FLUTTER_V3.2.5_BACKEND_V3.6.5.md) y [procedimiento de transición](RUNBOOK_PROFILE_RECOVERY_V3.6.5.md).

## Evidencias

PostgreSQL 18.6 nuevo, solo 127.0.0.1 puerto 55365, SCRAM y credenciales efímeras. APP_ENV=test y RUN_POSTGRES_INTEGRATION_TESTS=1. Transporte MP simulado. Sin llamadas financieras reales.

| Ejecución | Aprobadas | Fallos | Errores | Omitidas |
|---|---:|---:|---:|---:|
| Focalizada | 64 | 0 | 0 | 0 |
| Recuperación tras añadir la verificación positiva del Customer | 3 | 0 | 0 | 0 |
| Suite inicial previa al aislamiento, 341.36 s | 1950 | 3 | 0 | 0 |
| Verificación posterior en orden de interferencia | 4 | 0 | 0 | 0 |
| **Cierre definitivo, única corrida autorizada tras la corrección, 375.30 s** | **1953** | **0** | **0** | **0** |

Las cifras se solapan. No sumarlas. En la ejecución completa pasaron las cuatro variantes REC-01 con contención, recuperación histórica de Order, webhook firmado duplicado, control de ticket e inventario, cartera verificada, reinicio concurrente, contrato y ventanas 3DS. Los tres fallos en test_redacted_failure (Customers, Cards, Orders) encontraron caplog vacío. La configuración fileConfig de Alembic deshabilita loggers existentes en el mismo proceso. Solo se modificó el destino de captura de esa prueba con un Logger aislado y el handler de pytest. Se mantuvieron las comprobaciones de categoría, HTTP, motivo y ausencia de datos sensibles. Se ejecutaron en secuencia test_terminal_retention_and_scope y los tres casos fallidos con resultado 4/4. En el cierre posterior se reutilizó la instancia aislada de PostgreSQL 18.6 con bases efímeras. La corrida definitiva incluye los tres casos de redacción, las cuatro variantes REC-01 y la comprobación de los tipos MIME de OpenAPI. JUnit local en .dg-recovery/v365/{focus,recovery,full,redaction,definitive}.xml. Instancia detenida y puerto sin respuesta.

## Dictamen

**GO local definitivo para V3.6.5.** El contrato 3DS declara 200 HTML, 204 sin contenido y errores JSON. Se corrigieron los metadatos de native_routes.py y se amplió la comprobación de tests/test_native_capabilities.py. Los dos OpenAPI son idénticos. La excepción temporal para QA se documentó como propuesta y no está activa. MOBILE_VALIDATED continúa en false. NO-GO para activación remota o 3DS móvil. Quedan pendientes la autorización de transición, respaldo remoto, confirmación documental del Customer, verificación de la Order actual, firma real, identidad de Cards y semántica de live_mode con el SDK, ruta mexicana de autenticación y homologación de Flutter. El plazo comercial puede ser menor que los 40 minutos del proveedor. No se fuerza renovación ni cancelación. Sin acceso remoto a Staging, sin modificaciones de Flutter, Angular o Production y sin publicación.

Se revisaron git diff, git status y git diff --check. El ZIP contiene 398 archivos, con cinco XML JUnit históricos excluidos y sin coincidencias de credenciales reales ni expedientes privados en los controles de nombres y contenido. La plantilla .env.example se conserva. Se preservó el candidato previo con SHA-256 b885277fd65b2fa96ceaf2a1401f9e40f42ba19ca1a28c5c4fb9f2d3c1668919 en .dg-recovery/v365/previous.

El ZIP tiene manifiesto externo .files.sha256 por archivo y .sha256 para el contenedor. No incluye bases locales, logs, expedientes privados ni respaldos.
