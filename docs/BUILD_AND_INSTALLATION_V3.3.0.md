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
| `app-staging-debug.apk` | `4e3e063ba9ae9b396b17267c4bf96d20765f1f028a485319a5fe70d7980372a7` |
| `app-production-debug.apk` | `b7aca87b3ac41023275827b458eecbb2aa2ec7da51413f2a1bb77a02c76d0fd5` |

Los APK de depuración no son deterministas: un rebuild produce otro hash. Registra siempre el hash del APK que instalas.
