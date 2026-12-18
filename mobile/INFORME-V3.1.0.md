# Informe Técnico — DulceGestión Mobile V3.1.0 (`3.1.0+6`)

**Versión:** `3.1.0+6` (Authentication, Payment & Premium Shopping Experience)  
**Compatibilidad de servidor:** Backend FastAPI V3.5.0 (`DulceGestion-Backend-V3.5.0-OpenAPI.json`)  
**Plataforma objetivo:** Flutter / Dart (`sdk >= 3.4.0 < 4.0.0`) y Android (`minSdk >= 23`, Kotlin + AndroidX)

## 1. Resumen Ejecutivo

Esta actualización transforma DulceGestión Mobile desde la base estabilizada `3.0.2+5` hacia una aplicación comercial lista para integrarse con FastAPI V3.5.0 y validarse en dispositivos Android físicos:

1. **Autenticación real con Google Sign-In**: Implementación nativa con AndroidX Credential Manager (`GetGoogleIdOption.Builder().setNonce(nonce)`), desafío previo `POST /auth/google/challenge`, intercambio `POST /auth/google`, flujo explícito de vinculación ante HTTP 409 (`POST /auth/google/link`), botón oficial multicolor y finalización de perfil (`PATCH /auth/me`).
2. **Sesiones persistentes y refresh rotatorio single-flight**: Login tradicional con `persistent_session: true`, almacenamiento cifrado de `access_token`, `refresh_token` y `session_id` en Android Keystore (`flutter_secure_storage`), coordinación single-flight en `POST /auth/refresh`, protección de mutaciones comerciales no idempotentes y nueva pantalla **Seguridad y sesiones** (`GET /auth/sessions`, `DELETE /auth/sessions/{session_id}`, `POST /auth/logout`).
3. **Corrección integral de Mercado Pago Checkout Pro**: Diagnóstico y resolución de la causa raíz que provocaba el salto a «Verificando el pago → Pago sin confirmar» sin abrir el checkout (rechazo de hosts `sandbox.mercadopago.com.mx` / `sandbox.mercadopago.com` en `authorizedUrl()` y `MainActivity.kt`, ausencia de `<queries>` en Android 11+ y falta de estado dedicado de error de apertura). Incorporación de Android Custom Tabs con respaldo a navegador externo y diagnóstico sanitizado.
4. **Rediseño transaccional de pagos (sin mascota)**: Eliminación completa de la mascota en todas las pantallas financieras, nueva pantalla `¡Pago exitoso!` con expansión circular verde, anillos concéntricos, check blanco dibujado progresivamente y feedback háptico disparado **exclusivamente** cuando el backend confirma `APROBADO`.
5. **Rediseño de Detalle de Producto y Seguimiento de Pedido**: Galería equilibrada con zoom (`InteractiveViewer`), jerarquía comercial limpia con SKU secundario, y seguimiento con folio abreviado (`PED-D334…0724`), copia rápida, modal de folio completo y línea de tiempo con iconos.

## 2. Victorias de V3.0.2 Preservadas

- Splash único color borgoña (`#6D0D1A`) con `@color/splash_background` intacto (sin `@color/splash_chocolate`).
- Home con cabecera segura (`SafeArea`), carrusel editorial de 6 banners con botón circular de flecha (sin píldora «Repostería artesanal» ni botón grande «Explorar catálogo»), categorías dinámicas y navegación inferior intacta.
- Fuentes locales `Baloo 2`, `Poppins` e `Inter` declaradas en `pubspec.yaml` con sus licencias.

## 3. Estado de Validación

- **Auditoría estática en sandbox**: 127 archivos `.dart` verificados, 0 errores de importación, 0 warnings de dependencias, contratos OpenAPI V3.5.0 verificados, 0 referencias a mascota en `lib/features/payments/`.
- **Validación en ejecución (pendiente local)**: Este entorno no dispone de Flutter SDK ni Dart SDK instalados. Debe ejecutarse localmente `flutter pub get`, `flutter analyze`, `flutter test` y compilación de APK en Android físico (ver `TEST_REPORT_V3.1.0.md` y `ANDROID_PHYSICAL_TEST_GUIDE.md`).
