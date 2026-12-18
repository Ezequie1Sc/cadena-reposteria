# Reporte de Pruebas Automatizadas

## Suite implementada (mocks controlados — cero escrituras a producción)
1. `test/unit/money_test.dart`: Parseo decimal exacto, suma y multiplicación en centavos.
2. `test/unit/validators_test.dart`: Política real de contraseñas (15–128 caracteres), contraseñas comunes, email y código postal.
3. `test/unit/error_interceptor_test.dart`: Mapeo HTTP 409 (cotización vencida), 503 (fallback OSRM) y 429 (`Retry-After`).
4. `test/unit/idempotency_manager_test.dart`: Formato de `Idempotency-Key`, reutilización en reintentos y limpieza tras confirmación.
5. `test/unit/models_serialization_test.dart`: Deserialización de `SessionProfile`, `Quotation` y `OrderTracking`.
6. `test/widgets/widgets_and_theme_test.dart`: Temas claro/oscuro, prevención de doble pulsación en `AppPrimaryButton` y badges de estado.
7. `integration_test/app_flow_test.dart`: Arranque inicial y navegación a bienvenida.

## Estado de ejecución
- **Ejecución de `flutter test`**: Pendiente de ejecutar en máquina local con Flutter SDK (el entorno generador no tiene SDK de Flutter instalado).
- **Auditoría estática de imports y sintaxis**: Ejecutada y aprobada en el entorno generador.
