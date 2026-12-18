# Compilación y validación interna 3.2.3+12

Usar el workspace Flutter con dependencias locales resueltas. Ejecutar secuencialmente. La distribución de fuentes excluye la caché y android/local.properties. En una copia nueva, el propietario debe tener configurado el SDK y restaurar las dependencias bloqueadas antes de usar --no-pub.

```powershell
$env:DG_OFFLINE="true"
flutter build apk --debug --no-pub --flavor staging --dart-define=APP_ENV=staging --dart-define=API_BASE_URL=https://dulcegestion-staging.onrender.com
flutter build apk --debug --no-pub --flavor production --dart-define=APP_ENV=production --dart-define=API_BASE_URL=https://cadena-reposteria.onrender.com
```

Gradle terminó en 21.0 y 20.7 segundos respectivamente. El segundo binario valida compilación. No instalar sobre una aplicación comercial. No se suministró GOOGLE_WEB_CLIENT_ID. Para OAuth, el propietario debe añadir el define público correspondiente únicamente a Production.

## Instalación manual interna

Comprobar el hash con Get-FileHash, el package y la firma antes de instalar. Solo con autorización del propietario y dispositivo aislado, usar `adb install build/app/outputs/flutter-apk/app-staging-debug.apk`. No desinstalar una versión con referencias pendientes si hay conflicto. Revisar la etiqueta QA, el indicador STAGING, el servidor y el aislamiento antes de continuar.

Aunque el piso escrito en Gradle es 23, maxOf(flutter.minSdkVersion, 23) toma 24 de FlutterExtension.kt línea 26 en el SDK instalado. Ambos binarios requieren API 24. No se forzó una degradación. Revisar con privacidad el permiso AD_ID del manifiesto fusionado antes de distribución.

## Release bloqueado

No se encontró android/key.properties. No se leyó ni creó material de firma. El propietario debe proveer la identidad autorizada fuera del paquete mediante las propiedades storeFile, storePassword, keyAlias y keyPassword ya contempladas en android/app/build.gradle.kts. Verificar primero la huella autorizada. Con autorización independiente y el Client ID público ya configurado, ejecutar según la variante aprobada.

```powershell
flutter build apk --release --no-pub --flavor staging --dart-define=APP_ENV=staging --dart-define=API_BASE_URL=https://dulcegestion-staging.onrender.com
flutter build apk --release --no-pub --flavor production --dart-define=APP_ENV=production --dart-define=API_BASE_URL=https://cadena-reposteria.onrender.com "--dart-define=GOOGLE_WEB_CLIENT_ID=$env:GOOGLE_WEB_CLIENT_ID"
```

Verificar con aapt dump badging, aapt dump xmltree del AndroidManifest.xml y apksigner verify --verbose --print-certs. Exigir debuggable falso, identidad esperada y coincidencia con la firma de distribución. No publicar automáticamente.

## Evidencia de los APK debug

Las tres primeras líneas de cada bloque indican ruta, bytes y SHA-256. Se muestran extractos del manifiesto empaquetado y de la verificación de firma con Android Build Tools 36.1.0. Las constantes finales corresponden a BuildConfig generado. Los defines se acreditan con los comandos anteriores y pruebas del canal, sin ejecutar APK. La inspección de 1165 entradas por APK no detectó nombres privados ni patrones de alta confianza de claves privadas, JWT, claves de acceso o tokens de proveedor. Es un escaneo acotado.

### staging

```text
build/app/outputs/flutter-apk/app-staging-debug.apk
243826935
CFC40E1B973A0B1D753A80F62DE8CF48325EFB4E40B395E638536B55F864D889
package: name='com.dulcegestion.mobile.staging' versionCode='12' versionName='3.2.3' platformBuildVersionName='16' platformBuildVersionCode='36' compileSdkVersion='36' compileSdkVersionCodename='16'
sdkVersion:'24'
uses-permission: name='android.permission.INTERNET'
uses-permission: name='android.permission.ACCESS_NETWORK_STATE'
uses-permission: name='android.permission.ACCESS_COARSE_LOCATION'
uses-permission: name='android.permission.ACCESS_FINE_LOCATION'
uses-permission: name='android.permission.ACCESS_WIFI_STATE'
uses-permission: name='com.google.android.gms.permission.AD_ID'
uses-permission: name='com.dulcegestion.mobile.staging.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'
application-label:'DulceGestión QA'
application-debuggable
launchable-activity: name='com.dulcegestion.mobile.MainActivity'  label='' icon=''
      A: android:debuggable(0x0101000f)=(type 0x12)0xffffffff
      A: android:allowBackup(0x01010280)=(type 0x12)0x0
      A: android:fullBackupContent(0x010104eb)=(type 0x12)0x0
      A: android:usesCleartextTraffic(0x010104ec)=(type 0x12)0x0
      E: activity (line=55)
        A: android:name(0x01010003)="com.dulcegestion.mobile.MainActivity" (Raw: "com.dulcegestion.mobile.MainActivity")
        A: android:exported(0x01010010)=(type 0x12)0xffffffff
      E: activity (line=74)
        A: android:name(0x01010003)="com.dulcegestion.mobile.MercadoPagoCardCaptureActivity" (Raw: "com.dulcegestion.mobile.MercadoPagoCardCaptureActivity")
        A: android:exported(0x01010010)=(type 0x12)0x0
        A: android:exported(0x01010010)=(type 0x12)0x0
      E: activity (line=92)
        A: android:exported(0x01010010)=(type 0x12)0x0
      E: activity (line=100)
        A: android:exported(0x01010010)=(type 0x12)0x0
        A: android:exported(0x01010010)=(type 0x12)0xffffffff
      E: activity (line=115)
        A: android:exported(0x01010010)=(type 0x12)0x0
        A: android:exported(0x01010010)=(type 0x12)0x0
        A: android:exported(0x01010010)=(type 0x12)0xffffffff
Verifies
Verified using v2 scheme (APK Signature Scheme v2): true
Signer #1 certificate DN: C=US, O=Android, CN=Android Debug
Signer #1 certificate SHA-256 digest: 1aecd825c4d7914481908eedcb5c5564495a23952b2c9b1a2a0de19bbe90ea22
  public static final String APPLICATION_ID = "com.dulcegestion.mobile.staging";
  public static final String FLAVOR = "staging";
  public static final int VERSION_CODE = 12;
  public static final String VERSION_NAME = "3.2.3";
  // Field from product flavor: staging
  public static final String AUTHORIZED_API_URL = "https://dulcegestion-staging.onrender.com";
  // Field from product flavor: staging
  public static final String FLAVOR_ENV = "staging";
```

### production

```text
build/app/outputs/flutter-apk/app-production-debug.apk
243827632
62F89DACBF05F8AAE840717B42C9114AAC05CFA71166724FF669289107426A71
package: name='com.dulcegestion.mobile' versionCode='12' versionName='3.2.3' platformBuildVersionName='16' platformBuildVersionCode='36' compileSdkVersion='36' compileSdkVersionCodename='16'
sdkVersion:'24'
uses-permission: name='android.permission.INTERNET'
uses-permission: name='android.permission.ACCESS_NETWORK_STATE'
uses-permission: name='android.permission.ACCESS_COARSE_LOCATION'
uses-permission: name='android.permission.ACCESS_FINE_LOCATION'
uses-permission: name='android.permission.ACCESS_WIFI_STATE'
uses-permission: name='com.google.android.gms.permission.AD_ID'
uses-permission: name='com.dulcegestion.mobile.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'
application-label:'DulceGestión'
application-debuggable
launchable-activity: name='com.dulcegestion.mobile.MainActivity'  label='' icon=''
      A: android:debuggable(0x0101000f)=(type 0x12)0xffffffff
      A: android:allowBackup(0x01010280)=(type 0x12)0x0
      A: android:fullBackupContent(0x010104eb)=(type 0x12)0x0
      A: android:usesCleartextTraffic(0x010104ec)=(type 0x12)0x0
      E: activity (line=55)
        A: android:name(0x01010003)="com.dulcegestion.mobile.MainActivity" (Raw: "com.dulcegestion.mobile.MainActivity")
        A: android:exported(0x01010010)=(type 0x12)0xffffffff
      E: activity (line=74)
        A: android:name(0x01010003)="com.dulcegestion.mobile.MercadoPagoCardCaptureActivity" (Raw: "com.dulcegestion.mobile.MercadoPagoCardCaptureActivity")
        A: android:exported(0x01010010)=(type 0x12)0x0
        A: android:exported(0x01010010)=(type 0x12)0x0
      E: activity (line=92)
        A: android:exported(0x01010010)=(type 0x12)0x0
      E: activity (line=100)
        A: android:exported(0x01010010)=(type 0x12)0x0
        A: android:exported(0x01010010)=(type 0x12)0xffffffff
      E: activity (line=115)
        A: android:exported(0x01010010)=(type 0x12)0x0
        A: android:exported(0x01010010)=(type 0x12)0x0
        A: android:exported(0x01010010)=(type 0x12)0xffffffff
Verifies
Verified using v2 scheme (APK Signature Scheme v2): true
Signer #1 certificate DN: C=US, O=Android, CN=Android Debug
Signer #1 certificate SHA-256 digest: 1aecd825c4d7914481908eedcb5c5564495a23952b2c9b1a2a0de19bbe90ea22
  public static final String APPLICATION_ID = "com.dulcegestion.mobile";
  public static final String FLAVOR = "production";
  public static final int VERSION_CODE = 12;
  public static final String VERSION_NAME = "3.2.3";
  // Field from product flavor: production
  public static final String AUTHORIZED_API_URL = "https://cadena-reposteria.onrender.com";
  // Field from product flavor: production
  public static final String FLAVOR_ENV = "production";
```
