# Limitaciones Conocidas y Dependencias Externas — DulceGestión Mobile V3.1.0

1. **Despliegue de FastAPI V3.5.0 en servidor público**:
   - Las funcionalidades de Google Sign-In (`/auth/google/challenge`, `/auth/google`, `/auth/google/link`), refresh rotatorio (`/auth/refresh`) y gestión de sesiones (`/auth/sessions`) requieren que el servidor apuntado por `API_BASE_URL` ejecute **FastAPI V3.5.0** (no V3.4.0).
2. **Configuración externa de Google Cloud Console**:
   - Para probar Google Sign-In en un dispositivo Android físico es indispensable registrar el **SHA-1** del keystore en Google Cloud Console y compilar la app pasando `--dart-define=GOOGLE_WEB_CLIENT_ID=...` coincidente con `GOOGLE_CLIENT_IDS` en el backend.
   - Sin `GOOGLE_WEB_CLIENT_ID`, la app informa claramente la falta de configuración y mantiene operativo el login tradicional.
3. **Soporte iOS de Google Sign-In y Custom Tabs**:
   - Los canales nativos `dulcegestion/google_auth` (AndroidX Credential Manager) y `dulcegestion/checkout` (Android Custom Tabs) están implementados para **Android** en `MainActivity.kt`. La implementación equivalente para iOS (`ASWebAuthenticationSession` / Google Sign-In iOS SDK) queda pendiente si se distribuye en App Store.
4. **Anomalía de datos de catálogo en backend de pruebas**:
   - En la captura real `image_7f01a1.jpg`, el producto **Flan** (`PROD-00012`) devuelve desde el backend una imagen correspondiente a una postal de San Francisco de Campeche. Esto es un dato de prueba en la base de datos/almacenamiento del servidor y debe corregirse desde el panel administrativo; la app móvil muestra fielmente la URL oficial del backend sin reemplazarla artificialmente.
5. **Capacidades aún no expuestas por FastAPI V3.5.0 para rol `CLIENTE`**:
   - Autoeliminación de cuenta de cliente, recuperación pública de contraseña por correo, verificación de correo de cliente, códigos promocionales, favoritos remotos sincronizados, notificaciones push remotas (FCM) y timbrado CFDI.
6. **Validación local pendiente**:
   - Dado que el entorno de generación no cuenta con Flutter SDK ni Android SDK, la ejecución de `flutter pub get`, `flutter analyze`, `flutter test` y `flutter build apk` debe realizarse localmente antes del despliegue final.
