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
| `app-staging-debug.apk` | `6d1f6511d78b7af68bc198e486347b0b95a81f6064334e7af77396a3142a3b78` |
| `app-production-debug.apk` | `a3d50897be2f7b5c1e3ceb927499da36d20ed314fe4fa8d895920fd05cb630a9` |

Los APK de depuración no son deterministas: un rebuild produce otro hash. Registra siempre el hash del APK que instalas.

## Verificación de estabilización (2026-12-17)

Comandos ejecutados en serie, sin procesos Gradle simultáneos:

| Paso | Código de salida | Resultado |
|---|---|---|
| `flutter analyze` | 0 | No issues found |
| `flutter test` | 0 | 283/283 |
| `flutter build apk --debug --flavor staging` | 0 | 218 288 908 B |
| `flutter build apk --debug --flavor production` | 0 | 218 288 684 B |
| `gradlew --no-daemon --max-workers=1 :app:lintStagingDebug` | 0 | 0 errores, 18 advertencias |

Lint tarda unos 17 minutos. No le pongas un límite de tiempo menor: un `timeout` corta al cliente y se reporta como «Gradle build daemon disappeared».

`flutter build` regenera `android/local.properties` sin escapar `C:`. `android/app/lint.xml` excluye solo ese archivo de `PropertyEscape`.
