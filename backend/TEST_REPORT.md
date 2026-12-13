> Para la candidata 3.6.3 consultar [la guía vigente](docs/TEST_REPORT_V3.6.3.md). El contenido anterior se conserva como referencia histórica.

# Validación V3.2

**1,694 aprobadas, 0 fallidas, 0 omitidas, 0 advertencias en 114.19 segundos.** Se ejecutó la suite completa con Linux, Python 3.12.16, PostgreSQL 19.0 local y RUN_POSTGRES_INTEGRATION_TESTS=1. Se obtuvieron 1,694 casos también con --collect-only. El resultado de pip check fue “No broken requirements found”. La versión V3.1 había dado 1,670 aprobadas y una advertencia en las ejecuciones independientes de Windows comunicadas por Ezequiel (177.63 s y 176.46 s).

La matriz COVERAGE_MATRIX.md recoge las carpetas y los recuentos de casos. Las pruebas sobre PostgreSQL incluyen instalación en una base vacía, migración histórica con credenciales y código anteriores, competencia POS/móvil por stock, repetición de cobros, devoluciones y cancelaciones concurrentes, revocación durante checkout y dos barridos de expiración. El caso tests/administracion/test_instalacion32.py ejecuta desde el login hasta el cierre de caja, incluyendo tarjeta inactiva, rollback, efectivo, segunda venta y reporte financiero. Las pruebas de volumen usan carritos de 1, 10, 50 y 100 productos. La integración HTTP de enrutamiento usa un servidor de prueba.

La advertencia previa procedía del fallback de starlette.testclient a HTTPX clásico. requirements-dev.txt incorpora httpx2 para TestClient. HTTPX permanece como dependencia del adaptador OSRM. Referencia del mantenedor: https://starlette.dev/testclient/

## Reproducción en Windows

Crea una base PostgreSQL local **desechable** con nombre reposteria_audit_test y un usuario de prueba con permiso CREATEDB para las pruebas de instalación y migración. Elige su contraseña local. Desde la carpeta backend ejecuta lo siguiente en PowerShell. Sustituye los dos marcadores de conexión, con la contraseña codificada para URL si incluye caracteres reservados.

```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\python -m pip install -r requirements-dev.txt
$env:TEST_DATABASE_URL = 'postgresql+psycopg://USUARIO:CLAVE@127.0.0.1:5432/reposteria_audit_test'
.\scripts\validate.ps1
```

Si tu instalación restringe los scripts de PowerShell, puedes ejecutar los mismos pasos de validación directamente:

```powershell
$env:RUN_POSTGRES_INTEGRATION_TESTS = '1'
.\.venv\Scripts\python -m pip check
.\.venv\Scripts\python -m pytest -q --tb=short
```

El informe describe las pruebas realizadas durante esta entrega en Linux. No se ejecutaron los binarios de Windows, una carga de producción ni operaciones contra un proveedor bancario, Render o Supabase.
