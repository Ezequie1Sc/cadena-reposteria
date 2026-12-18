# Guía de Seguridad de Sesiones — DulceGestión Mobile V3.1.0

## 1. Almacenamiento Cifrado de Credenciales
`SecureStorageService` utiliza `flutter_secure_storage` con `AndroidOptions(encryptedSharedPreferences: true)` (respaldado por Android Keystore) y `KeychainAccessibility.first_unlock_this_device` en iOS.

Se almacenan únicamente:
- `dg_access_token` (JWT Bearer de corta duración)
- `dg_refresh_token` (token opaco rotatorio de 64 caracteres)
- `dg_session_id` (identificador de la sesión persistente actual)
- Llaves de idempotencia y diario de compra por cuenta (`PurchaseJournal`)

No se guardan contraseñas, CVV, números de tarjeta ni `id_token` de Google en almacenamiento persistente.

## 2. Renovación Single-Flight y Prevención de Reuso
- `ApiTokenRefreshAdapter` mantiene un único `Future<TokenPair?>? _inFlight`: si múltiples peticiones concurrentes reciben HTTP 401, solo se ejecuta **una** llamada `POST /auth/refresh`.
- El cliente `Dio` de refresh está aislado y no pasa por `AuthInterceptor`, evitando recursión infinita.
- Al recibir HTTP 200, `saveSessionTokens` reemplaza atómicamente `access_token`, `refresh_token` y `session_id`.
- Si `POST /auth/refresh` responde `401`, `403`, `receiveTimeout` o `connectionError`, el `refresh_token` se elimina inmediatamente del almacenamiento seguro para **nunca reutilizar un token potencialmente rotado** (lo cual activaría la detección de reuso y revocación global del servidor).

## 3. Protección de Mutaciones Comerciales
`AuthInterceptor.isSafeToAutoRetry()` autoriza el reintento transparente post-refresh **únicamente** para solicitudes seguras o idempotentes (`GET`, `HEAD`, `OPTIONS`, `PATCH /auth/me`, `POST /movil/cotizaciones`, `DELETE /auth/sessions/*`).  
Nunca reintenta silenciosamente `POST /movil/checkout`, `POST /movil/pedidos/{oid}/checkout-pro`, `POST /pagos` ni `POST /mis-pedidos/{oid}/cancelar`.

## 4. Gestión de Sesiones en Perfil («Seguridad y sesiones»)
- Consulta `GET /auth/sessions` mostrando exclusivamente los campos reales del servidor: referencia corta de `id`, fecha de creación (`creada`), última actividad (`ultima_actividad`) y vencimiento (`vence`).
- Identifica la sesión actual comparando `session.id == currentSessionId` sin inventar nombres de dispositivo, IPs ni ubicaciones.
- Permite revocar una sesión individual (`DELETE /auth/sessions/{session_id}`) o cerrar todas (`POST /auth/logout`).
