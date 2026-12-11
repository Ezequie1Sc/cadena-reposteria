# Informe de pruebas de Backend V3.6.0

## Entorno

Las pruebas se ejecutaron localmente con el entorno virtual existente `.venv` y Python 3.12.10.

La suite de integración usó un clúster PostgreSQL 18.6 nuevo, desechable y restringido a loopback en `127.0.0.1:55432`, con base `reposteria_audit_test`. No se usó Supabase ni la base de producción.

Se habilitaron `RUN_POSTGRES_INTEGRATION_TESTS=1` y `TEST_DATABASE_URL` con la base local aislada. El proveedor Mercado Pago se simuló mediante transporte HTTP sintético.

## Resultados reales

| Ejecución | Aprobadas | Fallidas | Errores | Omitidas | Duración |
|---|---:|---:|---:|---:|---:|
| Pruebas específicas de autenticación, nativos, cartera, migraciones, concurrencia y seguridad | 863 | 0 | 0 | 0 | 110,75 s |
| Prueba específica del contrato OpenAPI y capacidades | 12 | 0 | 0 | 0 | 9,89 s |
| Suite completa pytest de la auditoría final | 1,867 | 0 | 0 | 0 | 244,946 s |

La evidencia JUnit completa está en:

- `.dg-recovery/360-targeted.xml`
- `.dg-recovery/360-current.xml`
- `.dg-recovery/360-contract-targeted.xml`
- `.dg-recovery/360-final-audit.xml`

## Comparación con V3.5.1

- V3.5.1: 1,804 pruebas aprobadas en 243,718 segundos.
- V3.6.0 anterior a esta auditoría: 1,866 pruebas aprobadas.
- V3.6.0 de la auditoría final: 1,867 pruebas aprobadas en 244,946 segundos.
- Incremento observado: 63 pruebas nuevas o ampliadas.
- Ninguna prueba quedó omitida o fallida en la ejecución completa actual.

## Migración y contrato

- Alembic head único: `d36000100001`.
- Down revision: `d35000100001`.
- Las migraciones de upgrade y downgrade fueron cubiertas por las pruebas existentes y nuevas sobre bases desechables.
- OpenAPI con administración habilitada: versión `3.6.0`, especificación `3.1.0`, 137 rutas y 178 operaciones HTTP.
- OpenAPI con administración deshabilitada: 129 rutas y 168 operaciones HTTP.
- Las 130 rutas y 170 operaciones de V3.5.1 están presentes en el perfil V3.6.0 con administración habilitada.
- No se detectaron rutas, métodos HTTP ni nombres de esquemas anteriores eliminados.
- El documento definitivo equivalente al perfil de despliegue administrativo es `docs/DulceGestion-Backend-V3.6.0-OpenAPI.json`.
- Se añadió una prueba automática que exporta ambos perfiles y verifica la presencia de todo el contrato V3.5.1.

## Validación de arranque

- `pip check`: sin dependencias incompatibles.
- `pip-audit`: sin vulnerabilidades conocidas en `requirements.txt` y `requirements-dev.txt`.
- Uvicorn local en loopback respondió `200` en `/health`.
- `/openapi.json` sirvió la versión 3.6.0 con especificación 3.1.0.
- El clúster temporal se detendrá al finalizar esta validación.

## Cobertura financiera

Las pruebas específicas cubrieron idempotencia, respuesta perdida, webhook duplicado, exclusión de medios, tarjeta ajena, doble alta, alta concurrente, tarjeta vencida, tarjeta predeterminada concurrente, baja incierta, pago aprobado con registro fallido, sanciones de cuerpo financiero y ausencia de tokens en logs.
