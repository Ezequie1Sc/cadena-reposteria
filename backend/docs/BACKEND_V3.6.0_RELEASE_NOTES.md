# DulceGestión Backend V3.6.0

Candidato local de Checkout API Orders y cartera. Incluye discriminación de producto en intentos históricos, reserva compartida, consulta autenticada de capacidades, creación y consulta de pagos, cartera, selección predeterminada, baja y webhook de Orders. La habilitación de cobros nativos permanece bloqueada por la aceptación pendiente de credenciales y 3DS Android.

La migración es incremental. El contrato anterior conserva sus rutas y CheckoutResponse. Los resultados reproducidos se consignan en TEST_REPORT_V3.6.0.md. La versión carece de aceptación funcional externa.

## Resultado verificado

- Suite completa de la auditoría final: 1,867 pruebas aprobadas, 0 fallidas, 0 omitidas.
- Tiempo registrado: 244,946 segundos sobre PostgreSQL 18.6 aislado en loopback.
- Pip check: sin dependencias incompatibles.
- pip-audit: sin vulnerabilidades conocidas en los manifiestos fijados.
- Alembic: head único d36000100001.
- OpenAPI generado: 137 rutas y 178 operaciones HTTP con `ADMINISTRACION_HABILITADA=true`.
- Con administración deshabilitada: 129 rutas y 168 operaciones HTTP.
- Compatibilidad: las 130 rutas y 170 operaciones de V3.5.1 están presentes en el perfil habilitado de V3.6.0.
- No falta ninguna ruta ni esquema previo; las ocho operaciones nuevas son de capacidades móviles, cartera y webhook Checkout API.
- Health y arranque Uvicorn: `/health` respondió 200 en loopback.

## Archivos y responsabilidades

| Área | Archivos |
|---|---|
| Registro, configuración y errores | app/main.py, app/core/config.py, app/core/errors.py |
| Contratos de cartera y pagos nativos, validación del cuerpo | app/modules/payments/native_routes.py, app/modules/payments/native_body.py |
| Reserva, exclusión entre medios, conciliación y webhooks | app/modules/payments/checkout.py, checkout_routes.py, mp_orders.py, mercado_pago.py |
| Modelo de intento y cotización móvil | app/modules/mobile/model.py, app/modules/mobile/service.py |
| Esquema financiero | alembic/versions/d36000100001_wallet.py |
| Pruebas nuevas | tests/test_native_capabilities.py, tests/commercial/test_native_orders.py, tests/administracion/test_native_wallet.py |
| Pruebas ampliadas | tests/integration/test_commerce_concurrency.py, tests/security/test_http_security.py |
| Nuevo head en pruebas existentes de actualización | tests/administracion/test_instalacion32.py, test_migracion33.py, test_pos_migrado.py, test_upgrade31.py |
| Documentación y contrato | docs/ y excepciones de .gitignore para los entregables |

## Documentos de entrega

- [Contrato OpenAPI](DulceGestion-Backend-V3.6.0-OpenAPI.json) y [guía para Gemini Neon](FLUTTER_V3.2.0_NATIVE_PAYMENT_HANDOFF.md).
- [Compatibilidad de Mercado Pago](MERCADO_PAGO_NATIVE_PAYMENT_COMPATIBILITY.md) y [decisión de producto](MERCADO_PAGO_PRODUCT_DECISION.md).
- [Pago nativo](NATIVE_CARD_PAYMENT_GUIDE.md), [tarjetas guardadas](SAVED_CARDS_API_GUIDE.md), [3D Secure](THREE_DS_INTEGRATION_GUIDE.md) e [integración móvil](MOBILE_API_INTEGRATION_V3.6.0.md).
- [Estados](PAYMENT_STATE_MACHINE_V3.6.0.md), [idempotencia y conciliación](PAYMENT_IDEMPOTENCY_V3.6.0.md) y [auditoría de seguridad](PAYMENT_SECURITY_AUDIT_V3.6.0.md).
- [Migración](DATABASE_MIGRATION_V3.6.0.md), [despliegue y rollback](DEPLOYMENT_AND_ROLLBACK_V3.6.0.md) y [resultados de pruebas](TEST_REPORT_V3.6.0.md).
