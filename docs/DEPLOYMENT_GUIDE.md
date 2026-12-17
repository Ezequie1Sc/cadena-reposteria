# Guía de Despliegue y Publicación

## 1. Identidad provisional
- **Application ID / Bundle ID**: `com.dulcegestion.mobile` (confirmar antes de la primera publicación).
- **Nombre visible**: `DulceGestión`
- **Versión inicial**: `1.0.0+1`
- **Logotipo**: Se incluye versión vectorial provisional (`assets/images/branding/dulcegestion_logo.svg`) e iconos adaptativos generados; confirmar arte final antes de publicar.

## 2. Firma segura de producción (Android)
1. Genera tu keystore privado en una ruta **fuera** del repositorio:
   ```powershell
   keytool -genkey -v -keystore C:\secrets\dulcegestion-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias dulcegestion_release
   ```
2. Copia `android/key.properties.example` a `android/key.properties` y completa tus contraseñas y ruta local.
3. Verifica que `android/key.properties` y `*.jks` estén ignorados por `.gitignore`.
4. Genera el bundle firmado:
   ```powershell
   flutter build appbundle --release --dart-define=API_BASE_URL=https://cadena-reposteria.onrender.com
   ```

## 3. Preparación para iOS (macOS + Xcode)
1. Abre `ios/Runner.xcworkspace` en Xcode.
2. Configura Signing & Capabilities con tu Team ID y Bundle Identifier definitivo.
3. Ejecuta `flutter build ipa --release --dart-define=API_BASE_URL=https://cadena-reposteria.onrender.com`.

## 4. Estado de compilación actual
- **Compilación realizada**: Ninguna (sin Flutter SDK en el entorno de generación).
- **Compilación pendiente**: APK, AAB e IPA en estación local con firma de distribución.
