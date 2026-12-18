# Reporte de Pruebas y Auditoría — DulceGestión Mobile V3.1.0 (`3.1.0+6`)

## 1. Transparencia del Entorno de Ejecución

> **Importante:** Este entorno de generación **no dispone de Flutter SDK ni Dart SDK instalados**. Por lo tanto, `flutter pub get`, `flutter analyze`, `flutter test` y `flutter build apk` **no fueron ejecutados** aquí y quedan marcados como **pendientes de validación local** en la máquina del desarrollador. No se fabrican ni simulan resultados de ejecución.

## 2. Auditoría Estática Ejecutada (Aprobada)

| Verificación estática | Resultado |
|---|---|
| Archivos Dart auditados (`lib/` + `test/`) | **127 archivos** |
| Resolución de imports relativos y `package:` | **0 errores, 0 warnings** |
| Versión en `pubspec.yaml` | **`3.1.0+6`** |
| Contratos OpenAPI V3.5.0 (`/auth/google/*`, `/auth/refresh`, `/auth/sessions`, `/movil/*`) | **100 % alineados** |
| Ausencia de mascota en `lib/features/payments/` | **0 referencias** |
| Preservación de splash Android (`@color/splash_background`, sin `splash_chocolate`) | **Verificado** |
| Android Manifest `<queries>` (HTTPS + Custom Tabs) y Gradle AndroidX Credential Manager | **Verificado** |
| Fuentes locales (`Baloo 2`, `Poppins`, `Inter`) presentes en `assets/fonts/` | **Verificado** |
| Ausencia de secretos privados, `.env` o keystores en el paquete | **Verificado** |

## 3. Inventario de Pruebas Automatizadas Incluidas

Se conservaron los 21 archivos de prueba base de V3.0.2 (actualizando únicamente las aserciones de títulos V3.1.0 en `commercial_payment_test.dart`, `v31_commerce_routes_test.dart`, `commercial_contract_test.dart` y `external_auth_contract_test.dart`) y se añadieron **3 nuevas suites**:

1. `test/unit/auth_v310_security_test.dart` (7 pruebas):
   - `persistent_session: true` y lectura de `refresh_token`/`session_id` en login.
   - Flujo `POST /auth/google/challenge` → `POST /auth/google` (HTTP 409) → `POST /auth/google/link`.
   - Coordinación single-flight en `ApiTokenRefreshAdapter` ante llamadas concurrentes.
   - Eliminación inmediata de `refresh_token` tras HTTP 401 para impedir reuso.
   - Protección de `AuthInterceptor.isSafeToAutoRetry` bloqueando reintentos automáticos en `POST /movil/checkout`, `checkout-pro` y `/pagos`.
   - Renovación transparente y reintento de `GET /auth/me` tras 401 sin cerrar sesión.
   - Serialización estricta de `AuthSessionInfo`.
2. `test/widgets/payment_v310_experience_test.dart` (4 pruebas):
   - Validación de hosts oficiales de Mercado Pago (producción + sandbox) y rechazo de URLs maliciosas.
   - Reporte real de fallo de lanzamiento externo (`no_browser`).
   - Verificación en los 8 estados de `FinancialState` de que no se renderiza ningún `Image` (sin mascota).
   - Regla estricta: solo `APROBADO` + `APROBADO` produce `FinancialState.approved`.
3. `test/widgets/product_and_order_v310_test.dart` (2 pruebas):
   - Jerarquía comercial de `ProductDetailScreen` con categoría, precio MXN, stock y SKU secundario.
   - Abreviatura de folio largo `PED-D334…0724` en `OrderDetailScreen` a 320 dp sin desbordamiento y apertura del diálogo de folio completo.

## 4. Comandos Pendientes de Ejecución Local
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release \
  --dart-define=API_BASE_URL=https://cadena-reposteria.onrender.com \
  --dart-define=GOOGLE_WEB_CLIENT_ID=TU_WEB_CLIENT_ID.apps.googleusercontent.com
```
