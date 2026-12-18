# Auditoría de Seguridad — DulceGestión Mobile V3.2.0

- **Cero almacenamiento de datos bancarios sensibles:** Nunca se persiste PAN completo, CVV, PIN ni contraseñas bancarias en `SecureStorageService`, `SharedPreferences`, `PurchaseJournal`, logs ni estado global.
- **Limpieza en memoria:** `AddCardScreen.dispose()` limpia los controladores de número y CVV y desactiva `FLAG_SECURE`.
- **Protección de pantalla (`FLAG_SECURE`):** `MainActivity.kt` activa `WindowManager.LayoutParams.FLAG_SECURE` al entrar a `AddCardScreen` para bloquear capturas de pantalla y vistas previas en el selector de aplicaciones Android.
- **Canales nativos aislados:** `dulcegestion/native_payment` no transmite PAN ni CVV; `dulcegestion/google_auth` (Android Credential Manager + `nonce`) y `dulcegestion/checkout` (allowlist exacta `www.mercadopago.com.mx` y `www.mercadopago.com`) permanecen intactos.
- **Feature Flag seguro:** `AppConfig.supportsNativeCardPayments = false` impide invocar rutas inexistentes en producción hasta la publicación del Backend V3.6.0.
