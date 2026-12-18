# Guía de Integración y Validación Local — DulceGestión Mobile V3.0.1 Editorial

## 1. Requisitos del Entorno
- Flutter `3.44.1` (canal stable) y Dart `3.12.1` (compatible con `sdk: '>=3.4.0 <4.0.0'`).
- Android SDK / JDK 17 configurado para compilación Android.
- Backend FastAPI V3.4.0 en ejecución (local o staging) para pruebas de integración reales.

## 2. Instalación y Validación Paso a Paso (Windows PowerShell)
```powershell
cd DulceGestion-Mobile-Flutter-V3.0.1-Editorial
flutter --version
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
```

> **Nota sobre `pubspec.lock`:** No se incluyó un `pubspec.lock` fabricado manualmente tras retirar `google_fonts`. Al ejecutar `flutter pub get`, Flutter generará el archivo `pubspec.lock` real y actualizado para tu entorno.

## 3. Pruebas Específicas Recomendadas
```powershell
flutter test test/unit/category_icon_resolver_test.dart
flutter test test/unit/external_auth_contract_test.dart
flutter test test/unit/v301_editorial_regression_test.dart
flutter test test/widgets/order_regression_test.dart
flutter test test/widgets/v2_premium_redesign_test.dart
flutter test test/widgets/storefront_layout_test.dart
flutter test test/widgets/premium_checkout_test.dart
flutter test test/widgets/commerce_navigation_test.dart
flutter test test/widgets/widgets_and_theme_test.dart
flutter test test/widgets/v31_commerce_routes_test.dart
```

## 4. Configuración del Backend
Configura la URL base del backend mediante `--dart-define` al ejecutar localmente:
```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```
