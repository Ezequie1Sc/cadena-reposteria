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

## 3. Aplicación normal contra Staging en V3.8

Reutilizar el proyecto y los clientes OAuth existentes. Confirmar que el paquete `com.dulcegestion.mobile` y la huella SHA-1 de la firma instalada coincidan con el cliente Android y que su ID esté permitido en `GOOGLE_PRESENTER_IDS`. El flavor QA con sufijo `.staging` mantiene Google deshabilitado.

```bash
flutter run --flavor demo --dart-define=APP_ENV=demo --dart-define=API_BASE_URL=https://dulcegestion-staging-v365.onrender.com
```

En demo se utiliza primero `GOOGLE_WEB_CLIENT_ID` si se indicó al compilar. Si Staging tiene una sola audiencia web en `GOOGLE_CLIENT_IDS`, el desafío incluye su ID público y el cliente puede usarlo automáticamente. Si hay varias, añadir `--dart-define=GOOGLE_WEB_CLIENT_ID=<WEB_CLIENT_ID>` con el cliente web existente. Sin una audiencia disponible se indica `google_client_id_missing`.

Probar en un Android con Google Play Services el acceso con cuenta de prueba, la cancelación y la vinculación de un correo local. Mantener activa la validación de nonce.
