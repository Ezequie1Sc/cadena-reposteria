# Changelog

## [1.0.0+1] — 2026-12-03
### Agregado
- Proyecto completo Flutter/Dart con arquitectura modular por funcionalidades y cero dependencias de codegen pendiente.
- Sistema de diseño centralizado (Chocolate & Cream claro y Dark Cocoa oscuro) con fuente Inter local y activos editoriales WebP.
- Biblioteca completa de widgets reutilizables, skeleton loaders, microinteracciones y sistema centralizado de toasts.
- Reproducción fiel de las 10 pantallas aprobadas y diseño original coherente para favoritos, sucursales, direcciones, SPEI, confirmación, pedidos, seguimiento, tickets, notificaciones, perfil, seguridad y configuración.
- Integración real con FastAPI V3.2 (Render por defecto vía `--dart-define`), validación estricta de rol cliente, aritmética monetaria en centavos e idempotencia durable en checkout y pagos.
- Suite de pruebas unitarias, de widgets y de integración, más 20 documentos técnicos.

## [3.3.0+16] — 2026-12-17 · Secure Payment Experience
### Corregido
- El alta de tarjeta envía `X-Financial-Context` persistido; antes el Sandbox respondía 409 «Actualizar contexto financiero».
- Las resoluciones envían `financialGeneration` y no aplican valores por omisión.
- `SIN_ENVIO_TARJETA` y `ELIMINADA` cierran la recuperación del alta.
- `CHALLENGE_PENDIENTE` ya no se presenta como un «Pago sin confirmar» genérico.
- La animación de verificación quedaba activa detrás del diálogo final.
- 5 avisos del analizador en pruebas.
### Agregado
- REC-01 completo para pagos y altas: recuperación 404 → resolución → cotejo estricto → consentimiento explícito → reemplazo atómico del UUID.
- Cliente 3DS con clasificación estricta del HTML y vista Android aislada (`ThreeDsChallengeActivity`), solo en `staging`. La finalización visual nunca confirma el pago. Se mantiene deshabilitado mientras el backend informe `NO_DISPONIBLE` o `MOBILE_VALIDATED=False`.
- 85 pruebas nuevas (283 en total).
### Eliminado
- 3 archivos `.bak` de pruebas, respaldados con su SHA-256.

### Estabilización previa a homologación (3.3.0+16, sin cambio de versión)
- 3DS: el gesto de retroceso predictivo (Android 13+) devuelve «closed» mediante `OnBackInvokedCallback`.
- 3DS: el desafío se carga solo después de confirmarse el borrado asíncrono de cookies.
- 3DS: los textos de la vista pasan a `strings.xml`, sin cambiar el contenido.
- Ubicación: el permiso se verifica justo antes de suscribirse y `SecurityException` se reporta como `denied`.
- Lint de Android: 0 errores.
