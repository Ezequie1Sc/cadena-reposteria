# Resultados de pruebas de DulceGestión Backend V3.5.0

| Ejecución | Aprobadas | Fallidas | Omitidas | Duración |
|---|---:|---:|---:|---:|
| Línea base V3.4 sin PostgreSQL habilitado | 1665 | 0 | 77 | 246,33 s |
| V3.5 final con PostgreSQL 18 aislado y dependencias corregidas | 1780 | 0 | 0 | 221,08 s |

Se ejecutó la suite completa con `python -m pytest -q --tb=line`, APP_ENV=test y RUN_POSTGRES_INTEGRATION_TESTS=1. TEST_DATABASE_URL apuntó a una base reposteria_audit_test recién creada en un clúster privado de loopback. El clúster se detuvo al terminar. Para reproducir, utilizar un clúster desechable exclusivo cuyo rol de pruebas pueda crear bases auxiliares. La suite también utiliza SQLite efímero, claves RSA sintéticas y transporte HTTP simulado. La ejecución final carece de medición de cobertura de líneas.

La suite ejercitó upgrade y downgrade, preservación de historial financiero, registro Google concurrente, dos renovaciones simultáneas del mismo secreto, revocación por dispositivo, control de acceso y conciliaciones concurrentes. En pagos verificó el comportamiento ante indisponibilidad, credenciales rechazadas, respuesta incompleta, timeout y notificaciones repetidas. Durante el desarrollo se actualizaron las expectativas de head y la matriz de rutas públicas para las nuevas operaciones de autenticación. La ejecución final incluyó esos contratos.

El OpenAPI exportado coincidió con app.openapi() en configuración sintética y contiene 122 rutas. pip check pasó con certifi 2026.10.18 y opentelemetry-api 1.45.2 instalados. Quedan pendientes un ID token emitido por Google en Android y una compra de prueba oficial con redirección, webhook y regreso al dispositivo.
