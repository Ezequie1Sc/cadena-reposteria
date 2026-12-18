# DulceGestión Mobile V3.1.1 — Authentication Security Hardening

Versión entregada: 3.1.1+7. Se verificó el manifiesto compilado del APK debug.

El proveedor solicita un desafío para cada credencial y valida coherencia de identidad, rol y estado activo antes de vincular. Se preservan los contratos de FastAPI V3.5.0 y la navegación pendiente del flujo de acceso. El resultado real del análisis fue cero incidencias y la suite aprobó 124 pruebas. SECURITY_AUDIT_V3.1.1.md contiene los hallazgos y TEST_REPORT_V3.1.1.md registra la cobertura y los comandos.

## Compilación

Gradle resolvió las dependencias Android declaradas y sus transitivas con el wrapper normal. Tras la primera compilación exitosa se actualizó pubspec.yaml, se ejecutaron el análisis y las 124 pruebas y se recompiló el APK. Android Asset Packaging Tool confirmó el paquete com.dulcegestion.mobile con versionName 3.1.1 y versionCode 7.

- APK debug: `C:/Users/EZEQUIEL SALAZAR/Downloads/DulceGestion-Mobile-Flutter-V3.1.0/DulceGestion-Mobile-Flutter-V3.1.0/build/app/outputs/flutter-apk/app-debug.apk`
- Tamaño: 207628430 bytes
- SHA-256 del APK: `127173763A992DC538116FD7DCC3821FF06D6C216492650ADFBC9D57CF739F22`
- ZIP de fuentes: `C:/Users/EZEQUIEL SALAZAR/Downloads/DulceGestion-Mobile-Flutter-V3.1.0/DulceGestion-Mobile-Flutter-V3.1.0/DulceGestion-Mobile-Flutter-V3.1.1-Authentication-Security-Hardening.zip`

## Archivos modificados

- lib/features/auth/presentation/providers/auth_provider.dart
- lib/features/auth/data/repositories/auth_repository.dart
- lib/features/auth/domain/entities/auth_session.dart
- lib/features/auth/domain/services/external_auth_contract.dart
- lib/features/auth/presentation/screens/login_screen.dart
- lib/features/auth/presentation/screens/register_screen.dart
- lib/features/auth/presentation/widgets/google_sign_in_button.dart
- lib/core/storage/secure_storage_service.dart
- lib/core/network/auth_interceptor.dart
- test/unit/auth_v310_security_test.dart
- pubspec.yaml
- test/unit/auth_interceptor_test.dart
- CHANGELOG.md
- SECURITY_AUDIT_V3.1.1.md
- TEST_REPORT_V3.1.1.md
- INFORME-V3.1.1.md

Los originales se conservan en respaldo-pre-V3.1.1.zip, respaldo-l10n-pre-V3.1.1.zip y auth_interceptor_test.pre-v311.bak. La activación de generación de localizaciones en pubspec.yaml permitió superar la primera falla de compilación. El contenido de las localizaciones y el archivo de bloqueo de dependencias se verificaron contra sus respaldos.

## Validación física pendiente

1. Usar un dispositivo Android compatible con Play Services y una instancia de prueba FastAPI V3.5.0. Configurar el cliente OAuth Android para el paquete y la huella del certificado de la compilación de prueba. Configurar el cliente web en GOOGLE_WEB_CLIENT_ID al compilar y en las audiencias permitidas del servidor. Definir API_BASE_URL con el servidor de pruebas.
2. Instalar el APK configurado. Comprobar acceso Google directo y registro con consentimiento. Con una cuenta local de cliente activo que tenga el mismo correo, confirmar la vinculación, introducir la contraseña y seleccionar de nuevo la misma cuenta. Comprobar acceso, destino pendiente y restauración al reabrir.
3. Repetir con cuentas de prueba independientes para cancelar el segundo selector, cambiar de cuenta e introducir una contraseña incorrecta. Comprobar que otra sesión del mismo usuario siga activa y que la sesión temporal se revoque cuando corresponda.
4. Con Mercado Pago configurado en sandbox en el backend, usar comprador y medios de pago de prueba. Abrir Checkout Pro, probar aprobación, rechazo y cancelación. Volver a la app y comprobar el estado consultado al servidor y la ausencia de cargos o pedidos duplicados. Revisar también la recuperación tras cerrar y reabrir la aplicación.

Se autorizó el acceso a los repositorios de dependencias para la compilación Android. Las comprobaciones en un dispositivo y con servicios reales siguen pendientes.
