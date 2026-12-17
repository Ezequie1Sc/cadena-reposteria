# Compilación e instalación · Mobile 3.3.0+16

Requisitos verificados: Flutter 3.44.1, Dart 3.12.1, JDK Temurin 21, Gradle 9.1.0, AGP 9.0.1, Kotlin 2.3.20.

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug --flavor staging \
  --dart-define=APP_ENV=staging \
  --dart-define=API_BASE_URL=https://dulcegestion-staging-v365.onrender.com
flutter build apk --debug --flavor production \
  --dart-define=APP_ENV=production \
  --dart-define=API_BASE_URL=https://cadena-reposteria.onrender.com
```

`APP_ENV` y `API_BASE_URL` son **obligatorios**. `bootstrap.dart` compara ambos con el flavor nativo (`FLAVOR_ENV`, `AUTHORIZED_API_URL` y applicationId). Si falta o no coincide alguno, la app muestra «Configuración inválida» y no arranca. La validación es intencional y no debe desactivarse.

```bash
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
| `app-staging-debug.apk` | `fc9fc5f68a7de5c800937df528d011e8341d4c9836cd60154bf97a09af99d8e9` (con `APP_ENV=staging`, 245 520 999 B) |
| `app-production-debug.apk` | `a3d50897…30a9`, **inválido**: se compiló sin `APP_ENV` ni `API_BASE_URL` y muestra «Configuración inválida». Pendiente de recompilar con autorización. |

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

## Incidente: «Configuración inválida» (2026-12-17)

- **Síntoma:** al abrir el APK Staging aparecía «Configuración inválida. Instala la versión autorizada para este ambiente».
- **Causa raíz:** los comandos de esta guía y las compilaciones del 2026-12-17 omitieron `--dart-define=APP_ENV=staging`. Con `APP_ENV` vacío, `AppConfig.matchesAndroid` falla correctamente. La validación no tenía ningún defecto.
- **Corrección:** se recompiló con `APP_ENV=staging` y se instaló con `adb install -r`. `firstInstallTime` se conservó, así que los datos y el journal siguen intactos.
- **Evidencia:** la app inició en el dispositivo físico (Xiaomi, Android 13) con la actividad `MainActivity` en primer plano, la pantalla de inicio de sesión, la banda «STAGING» y sin errores `FATAL`/`E/flutter` en logcat.
