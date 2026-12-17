# Compilación e instalación · Mobile 3.3.0+16

Requisitos verificados: Flutter 3.44.1, Dart 3.12.1, JDK Temurin 21, Gradle 9.1.0, AGP 9.0.1, Kotlin 2.3.20.

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug --flavor staging \
  --dart-define=API_BASE_URL=https://dulcegestion-staging-v365.onrender.com
flutter build apk --debug --flavor production \
  --dart-define=API_BASE_URL=<URL de producción>
```

Salida: `build/app/outputs/flutter-apk/app-<flavor>-debug.apk`.

Instalación física (solo para el protocolo `ANDROID_3DS_HOMOLOGATION_PROTOCOL_V3.3.0.md`):

```bash
adb install -r build/app/outputs/flutter-apk/app-staging-debug.apk
```

Reglas:
- Ningún APK, AAB ni keystore se versiona (`.gitignore`).
- Los APK de esta entrega son de depuración y no se publican.
- La firma de liberación no forma parte de esta versión.
- Calcula el SHA-256 del APK instalado (`sha256sum`) y regístralo en la evidencia de homologación.

## Evidencia de la compilación local (2026-12-17)

| APK (debug, no publicado) | SHA-256 |
|---|---|
| `app-staging-debug.apk` | `3a6304410d9f06792449f757befb790c846ed533f20947ef3d8b5dc134e404bb` |
| `app-production-debug.apk` | `b72bb2ffe94f41484946f8f6e009e5ebb55081a60507965b00fc972bf0278150` |

Los APK de depuración no son deterministas: un rebuild produce otro hash. Registra siempre el hash del APK que instalas.
