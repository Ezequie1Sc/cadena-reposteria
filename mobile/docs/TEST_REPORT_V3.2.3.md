# Pruebas 3.2.3+12 · 12 de diciembre de 2026

| Ejecución | Análisis | Aprobadas | Fallidas | Omitidas | Tiempo del runner |
|---|---|---:|---:|---:|---:|
| Base sin cambios | Sin incidencias, 16.3 s | 162 | 0 | 0 | 25 s |
| Regresión final | Sin incidencias, 21.3 s | 194 | 0 | 0 | 28 s |
| Bootstrap con defines staging y canal production | — | 2 | 0 | 0 | 0 s redondeados |
| Bootstrap con defines production y canal staging | — | 2 | 0 | 0 | 0 s redondeados |

Los últimos dos renglones repiten pruebas de la suite con otros parámetros. Se ejecutó un solo comando Flutter a la vez, sin pub get, con NO_PROXY limitado a 127.0.0.1,localhost en el proceso de prueba. El primer intento de análisis sin acceso suficiente a la caché quedó bloqueado sin salida. Se identificó y canceló el proceso propio y se repitió la secuencia completa con acceso al SDK.

## Cobertura efectiva

Las 32 pruebas adicionales corresponden a 28 casos en test/unit/v323_financial_test.dart, dos en test/unit/v323_bootstrap_test.dart y dos en test/widgets/commercial_payment_test.dart. Se comprueban la puerta de arranque, una respuesta de redirección sin seguimiento, destinos externos sin transporte, campos del canal, modos restaurados, POST mediante Dio simulado, cuerpo con UUID interno de tarjeta, orden de persistencia, cancelación, fallos de escritura y lectura, JSON truncado, corrupción parcial, versión desconocida, concurrencia y cambio de sesión. Las recuperaciones HTTP 401, 403, 404, 409, 422, 429 y 503 no generan otro pago. Se verifica el caso de autorización de nuevo intento y la conciliación tras timeout.

La prueba de cartera inicialmente falló porque su fixture de alta habilitada carecía de clave pública. Ahora aporta un valor sintético. La prueba de selector exige consentimiento y ausencia de EditableText. Se sustituyeron UUID ficticios con formato inválido por UUID v4 sintéticos en los casos de persistencia. Las pruebas antiguas de éxito alojado incorporan pedido, reserva y acción. Sin ambiente válido, Google se espera deshabilitado. No se eliminaron casos. Una prueba de compra guardada agotó el tiempo al conservar la cola el contexto asíncrono de la prueba anterior. Se libera la cola al completar la última tarea y se volvió a ejecutar la suite.

## Alcance y reproducción

```powershell
$env:NO_PROXY = "127.0.0.1,localhost"
flutter analyze --no-pub
flutter test --no-pub -r expanded
flutter test --no-pub -r expanded --dart-define=APP_ENV=staging --dart-define=API_BASE_URL=https://dulcegestion-staging.onrender.com test/unit/v323_bootstrap_test.dart
flutter test --no-pub -r expanded --dart-define=APP_ENV=production --dart-define=API_BASE_URL=https://cadena-reposteria.onrender.com test/unit/v323_bootstrap_test.dart
flutter test --no-pub -r expanded --dart-define=DG_CAPTURE_V31=true test/widgets/v31_commerce_routes_test.dart
```

La exportación visual reproduce rutas con fixtures en temas claro y oscuro. Ver [checkout](evidence/v3.2.3-fixtures/fixture-checkout-claro.png), [selector](evidence/v3.2.3-fixtures/fixture-metodos-oscuro.png) y [resultado simulado](evidence/v3.2.3-fixtures/fixture-aprobado-claro.png). Estas imágenes no acreditan pagos ni ejecución en Android. No hubo emulador activo detectado ni instalación. Sin capturas de PCI Fields. No se ejecutaron pruebas instrumentadas Android ni de muerte real del proceso. No se midió porcentaje de cobertura. Las pruebas no acreditan OAuth real, red remota, webhooks, SDK en dispositivo, almacenamiento tras corte eléctrico, accesibilidad completa ni homologación.
