# Validación local de Backend V3.5.1 · Checkout Reliability & Recovery

| Ejecución | Aprobadas | Fallidas | Omitidas | Duración |
|---|---:|---:|---:|---:|
| Línea base V3.5.0, PostgreSQL 18 aislado habilitado | 1780 | 0 | 0 | 265,96 s |
| Regresión del candidato antes de ampliar la matriz de importes y errores HTTP | 1788 | 0 | 0 | 262,26 s |
| Suite completa con 14 casos adicionales frente a V3.5.0 | 1794 | 0 | 0 | 258,00 s |
| Validación específica de pagos y seguridad al ajustar los logs | 59 | 0 | 0 | 10,07 s |
| Política de vencimiento y conciliación, regresión completa previa al cierre | 1802 | 0 | 0 | 284,19 s |
| Backend 3.5.1 definitivo local, con cancelación manual previa y búsqueda histórica | **1804** | **0** | **0** | **278,17 s** |

La ejecución definitiva añade diez casos a los 1.794 del candidato anterior y 24 a los 1.780 de V3.5.0. Evidencia final en `.dg-recovery/351-release.xml` y `.dg-recovery/351-release.txt`. Pytest completó la suite sin advertencias reportadas. El clúster se detuvo al finalizar. Además de TestClient, se inició Uvicorn en un puerto efímero de loopback con configuración sintética: /health respondió 200, /openapi.json coincidió con el archivo exportado y el servidor se cerró. La revisión del diff no encontró errores de espacios. Git avisó sobre normalización LF/CRLF en una guía Markdown.

La ejecución completa utilizó APP_ENV=test, RUN_POSTGRES_INTEGRATION_TESTS=1 y un clúster PostgreSQL 18 desechable en 127.0.0.1:56451 con base reposteria_audit_test. Se detuvo al finalizar. El conjunto combina fixtures locales de SQLite y pruebas PostgreSQL para locks, migraciones y concurrencia. El proveedor HTTP fue simulado. La evidencia JUnit se encuentra en .dg-recovery/351-final.xml y el resumen de consola en .dg-recovery/351-final.txt. Las ejecuciones completas no informaron advertencias. La captura separada de ejemplos emitió una advertencia de Pytest sobre la reescritura de aserciones de anyio previamente importado.

Los 14 casos adicionales cubren recuperación de un ID sin enlace, siete entradas de URL no utilizables, cinco estados HTTP adicionales y tres compras independientes en una prueba. También se extendió la prueba concurrente de PostgreSQL para consultar dos veces un intento interrumpido. Su resultado se verificó además por separado. La suite conserva las pruebas de OAuth, nonce, sesiones, refresh, RBAC, POS, webhooks, reservas, tickets y operaciones manuales.

pip check terminó sin dependencias incompatibles. Alembic informó un head, d35000100001. El arranque local con TestClient devolvió 200 en /health. El OpenAPI servido coincidió con app.openapi() y el JSON vuelto a leer de disco. La versión declarada es 3.5.1. Comparado con el respaldo de V3.5.0 bajo el mismo perfil administrativo, se conservaron 130 rutas, definiciones de operaciones y esquemas de seguridad. CheckoutResponse añade accion, estado_pedido y estado_reserva.

La recuperación sin ID se comprobó mediante búsqueda oficial simulada, incluida una búsqueda vacía que bloquea cualquier nuevo envío. En PostgreSQL 18 se verificó la liberación comercial con pago pendiente, confirmación oficial de cancelación, vigencia histórica, aprobación posterior, stock insuficiente, recogida recuperable, entrega a domicilio derivada a revisión, eventos duplicados y competencia entre webhook y vencimiento. Los tests de timeout de la línea base conservan el fallo simulado y verifican ahora que una sola creación vaya seguida de búsqueda y lectura.

La prueba de extremo a extremo con dispositivo y proveedor real en sandbox sigue pendiente. Debe cubrir la latencia de búsqueda, la forma de la respuesta al consultar por ID, cancelación concurrente, webhook firmado y el retorno móvil. El incidente real permanece exclusivamente en diagnóstico de lectura.
