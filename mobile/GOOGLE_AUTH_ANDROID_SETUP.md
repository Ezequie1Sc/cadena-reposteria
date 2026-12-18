# Guía de Configuración — Google Sign-In en Android (DulceGestión Mobile V3.1.0)

## 1. Arquitectura Implementada

La aplicación utiliza **AndroidX Credential Manager** nativo en `MainActivity.kt` (canal `dulcegestion/google_auth`) integrado directamente con el contrato seguro de FastAPI V3.5.0:

1. `POST /auth/google/challenge` → el backend emite un `nonce` de un solo uso (vigencia 5 minutos).
2. `GetGoogleIdOption.Builder().setServerClientId(GOOGLE_WEB_CLIENT_ID).setNonce(nonce).build()` → Google emite un `id_token` firmado que incluye `aud == GOOGLE_WEB_CLIENT_ID` y el `nonce` exacto.
3. `POST /auth/google` con `{"id_token": "..."}` → el backend valida firma, audiencia, expiración y nonce.
4. Si el backend responde **HTTP 409** (correo existente con contraseña local), la app abre el modal **Vincular cuenta con Google** para autenticar con contraseña y ejecutar `POST /auth/google/link`.

> **Seguridad:** `GOOGLE_REQUIRE_NONCE` permanece activo en el backend. Nunca se simula login ni se omiten validaciones criptográficas.

## 2. Configuración en Google Cloud Console

1. Crea o selecciona el proyecto en **Google Cloud Console → APIs y servicios → Credenciales**.
2. Configura la **Pantalla de consentimiento OAuth** (nombre: `DulceGestión`, correos de prueba si está en estado Testing).
3. Crea un **ID de cliente OAuth de tipo Aplicación web** (*Web Client ID*). Este valor es público y debe coincidir en:
   - Variable de entorno del backend: `GOOGLE_CLIENT_IDS=<WEB_CLIENT_ID>`
   - Compilación Flutter: `--dart-define=GOOGLE_WEB_CLIENT_ID=<WEB_CLIENT_ID>`
4. Crea un **ID de cliente OAuth de tipo Android** con:
   - Nombre de paquete: `com.dulcegestion.mobile`
   - Huella digital **SHA-1** de tu keystore de depuración (y otra credencial Android para el keystore de release / Play App Signing).

### Cómo obtener tu SHA-1 local (Windows / macOS / Linux)
```bash
cd android
./gradlew signingReport
```
*(No se incluyen huellas SHA-1 ni Client IDs inventados en el repositorio.)*

## 3. Comando de Compilación y Ejecución

```bash
flutter run \
  --dart-define=API_BASE_URL=https://cadena-reposteria.onrender.com \
  --dart-define=GOOGLE_WEB_CLIENT_ID=TU_WEB_CLIENT_ID.apps.googleusercontent.com
```

Para generar APK de pruebas físicas:
```bash
flutter build apk --release \
  --dart-define=API_BASE_URL=https://cadena-reposteria.onrender.com \
  --dart-define=GOOGLE_WEB_CLIENT_ID=TU_WEB_CLIENT_ID.apps.googleusercontent.com
```

## 4. Comportamiento sin `GOOGLE_WEB_CLIENT_ID`
Si la app se compila sin `--dart-define=GOOGLE_WEB_CLIENT_ID=...`, el adaptador `AndroidGoogleSignInAdapter` falla limpiamente con código `google_client_id_missing` y muestra un aviso claro sin bloquear el acceso por correo y contraseña.
