# Changelog — DulceGestión Mobile

## [3.1.1+7] — Authentication Security Hardening

- Vinculación explícita con una segunda credencial Google, protección de sesiones temporales y renovación serializada.
- Registro Google con validación de consentimiento. Quince pruebas de regresión añadidas.
- Flutter Analyze sin incidencias y 124 pruebas aprobadas. APK debug compilado y verificado con versionName 3.1.1 y versionCode 7.

## [3.1.0+6] — Authentication, Payment & Premium Shopping Experience

### Agregado
- **Google Sign-In nativo en Android**: Canal nativo `dulcegestion/google_auth` en `MainActivity.kt` usando AndroidX Credential Manager (`1.3.0`) y Google ID (`1.1.1`) con vinculación obligatoria de `nonce` (`POST /auth/google/challenge` → `POST /auth/google`).
- **Vinculación explícita HTTP 409**: Flujo modal `GoogleAccountLinkDialog` para cuentas locales existentes que solicitan confirmación de credenciales y envío a `POST /auth/google/link`.
- **Botón oficial multicolor de Google**: Nuevo componente `GoogleSignInButton` en `LoginScreen` y `RegisterScreen`.
- **Sesiones persistentes y refresh single-flight**:
  - `POST /auth/login` envía `persistent_session: true`.
  - Almacenamiento cifrado de `access_token`, `refresh_token` y `session_id` en `SecureStorageService`.
  - `ApiTokenRefreshAdapter` con coordinación single-flight y descarte seguro de tokens consumidos o rechazados.
  - Pantalla **Seguridad y sesiones** en Perfil con listado real (`GET /auth/sessions`), insignia «Sesión actual», revocación individual (`DELETE /auth/sessions/{id}`) y cierre global (`POST /auth/logout`).
- **Android Custom Tabs + diagnóstico sanitizado para Mercado Pago**: Apertura preferente con `CustomTabsIntent` (barra borgoña `#6D0D1A`), fallback a navegador externo, `<queries>` para Android 11+ y `PaymentDiagnostics` sin tokens ni datos sensibles.
- **Nuevas pruebas automatizadas**: `auth_v310_security_test.dart`, `payment_v310_experience_test.dart` y `product_and_order_v310_test.dart`.

### Corregido
- **Mercado Pago Checkout Pro**: `HostedAttempt.authorizedUrl` y `MainActivity.kt` ahora aceptan los hosts oficiales de producción y sandbox (`www.mercadopago.com.mx`, `www.mercadopago.com`, `mercadopago.com.mx`, `mercadopago.com`, `sandbox.mercadopago.com.mx`, `sandbox.mercadopago.com`), corrigiendo el bloqueo silencioso que impedía abrir Checkout Pro en modo sandbox.
- **Fallo de apertura externo**: Cuando no hay navegador o el enlace no es válido, la app presenta el estado dedicado «No pudimos abrir Mercado Pago» en lugar de caer silenciosamente en «Verificando el pago».
- **Folio roto en Seguimiento**: Folios largos como `PED-D3343037D8A24B24BD0F82BB0724` se muestran abreviados en una sola línea (`PED-D334…0724`) con botón de copia y modal de folio completo.

### Cambiado
- **Pantallas de pago sin mascota**: Rediseño completo de `PaymentVisual` y `PurchaseScreen` con iconografía financiera moderna, anillos concéntricos en verificación y expansión circular verde con check blanco dibujado progresivamente en `¡Pago exitoso!` (solo cuando el backend confirma `APROBADO`).
- **Detalle de Producto**: Galería equilibrada con zoom (`InteractiveViewer`), jerarquía Categoría → Nombre → Precio MXN + Stock → Descripción → Selector compacto de cantidad → Referencia SKU secundaria.
- **Línea de tiempo de pedidos**: Nodos iconográficos por estado y tarjetas limpias para productos y resumen financiero.

## [3.0.2+5]
- Base editorial estabilizada con splash único `#6D0D1A`, fuentes locales Baloo 2 y Poppins, y 94 pruebas base.
