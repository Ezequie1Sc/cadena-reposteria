# Validación reproducible · 12 de diciembre de 2026

| Ejecución | Pasaron | Fallos / errores / omitidas | Segundos pytest | JUnit |
|---|---:|---|---:|---|
| 3.6.2 inicial | 1899 | 0 / 0 / 0 | 340.61 | [Base](TEST_REPORT_V3.6.3-baseline-junit.xml) |
| 3.6.3 focalizada final | 80 | 0 / 0 / 0 | 102.12 | [Focalizada](TEST_REPORT_V3.6.3-targeted-junit.xml) |
| 3.6.3 completa | 1922 | 0 / 0 / 0 | 369.40 | [Completa](TEST_REPORT_V3.6.3-junit.xml) |

Se conservaron los 1899 pares clase y nombre iniciales. Se incorporaron seis casos de resolución PostgreSQL, dos de concurrencia de eventos, dos de contrato y reintento HTTP y uno de OpenAPI. La matriz HTTP existente agregó doce casos por las rutas nuevas. Los XML proceden de pytest con hostname retirado. No sumar la ejecución focalizada a la completa.

## Reproducción

Usar Python 3.12 con requirements-dev.txt ya instalado, sin configuración privada, APP_ENV=test, PYTHONUTF8=1 y una instancia PostgreSQL desechable exclusiva en loopback. Configurar TEST_DATABASE_URL para el controlador postgresql+psycopg en 127.0.0.1, base reposteria_audit_test y usuario sintético con permisos para crear bases y esquemas de prueba. RUN_POSTGRES_INTEGRATION_TESTS=1. No usar estas fixtures sobre entornos persistentes. tests/conftest.py fuerza una URL de aplicación inoperante. Parte de la suite histórica usa SQLite efímera. Las carreras financieras y los upgrades usan conexiones PostgreSQL reales.

```powershell
python -m pip check
python -m alembic heads
python -m pytest -q -o cache_dir=.dg-recovery/cache363 tests/commercial/test_native_orders.py tests/administracion/test_native_wallet.py tests/administracion/test_migracion33.py tests/integration/test_commerce_concurrency.py tests/test_native_capabilities.py tests/administracion/test_financial_resolution.py
python -m pytest -q -o cache_dir=.dg-recovery/cache363 --junitxml=.dg-recovery/reproduction363.xml
```

Para exportar OpenAPI usar un proceso nuevo con las variables sintéticas de export_openapi_profile(True) en tests/test_native_capabilities.py antes de importar app.main. Serializar app.openapi() con json.dumps, ensure_ascii=False, indent=2 y salto final en los dos destinos. Se verificaron perfiles sin administración (134 rutas y 173 operaciones) y completo (142 rutas y 183 operaciones). La prueba compara JSON completo y preservación de métodos previos.

## Entorno y correcciones durante la prueba

Python 3.12.14 local compatible con .venv/Lib/site-packages. El ejecutable original de .venv no encontró su Python base. Todas las versiones fijadas coincidieron y pip check pasó. pip-audit dispone de servicios de consulta externos y no se ejecutó contra ellos. El warning inicial de permisos de caché se resolvió con cache_dir en el workspace.

PostgreSQL 18.6, puerto 55363, autenticación SCRAM, instancia nueva, cerrada al terminar. pg_ctl no pudo iniciar por restricciones del token de Windows. Se usó el ejecutable postgres en el mismo sandbox. En una base adicional se aplicó fresh_baseline.sql y upgrade a d36000200001. Se crearon roles NOLOGIN anon y authenticated con privilegios por defecto de tablas del esquema privado. Tras upgrade a d36000300001, has_table_privilege devolvió falso para SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES y TRIGGER en ambos roles. Se revirtió el ensayo.

Una ejecución intermedia dio 77 aprobadas y dos fallos en escenarios nuevos por consultar Checkout Pro para un intento nativo. Al aislarlos apareció además una dependencia del orden de importación de la tabla. Se corrigió la consulta de prueba y se registró la tabla en el modelo móvil. Ambos pasaron aislados, en el bloque de 80 y en la suite completa. No hubo tráfico financiero real.
