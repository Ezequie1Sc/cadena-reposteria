# Validación local de DulceGestión Mobile V3.1.1

| Ejecución | Resultado |
|---|---|
| flutter pub get --offline | Correcta con la caché instalada. pubspec.lock coincide byte por byte con el respaldo. |
| dart format sobre los archivos Dart modificados | Completado. |
| flutter analyze --no-pub | No issues found! Última ejecución en 24.1 s. |
| flutter test --no-pub --reporter expanded | 124 aprobadas, 0 fallidas. Última ejecución en 21 s. |
| flutter build apk --debug --no-pub | Compilación inicial de 3.1.0+6 correcta en 218.2 s. Recompilación de 3.1.1+7 correcta en 27.0 s. |
| aapt dump badging | com.dulcegestion.mobile, versionName 3.1.1, versionCode 7. |

El primer build en línea emitió avisos de javac por compatibilidad con Java 8 y notas por API obsoleta y operaciones sin comprobación de tipos. El análisis de Dart terminó con cero incidencias. El APK definitivo mide 207628430 bytes. SHA-256: `127173763A992DC538116FD7DCC3821FF06D6C216492650ADFBC9D57CF739F22`.

El usuario informó 109 pruebas en la base. Se añadieron 15 casos, sin desactivar pruebas. La primera ejecución de la suite detectó que el doble de almacenamiento del test de 401 tardío carecía de la nueva propiedad de generación. Se configuró ese valor conservando sus dos expectativas originales. El primer intento de compilación encontró una incompatibilidad entre l10n.yaml y generate: false. Se habilitó la generación y se comprobó que los tres archivos Dart generados seguían siendo idénticos a sus respaldos.

Doce casos del proveedor usan ProviderContainer, el repositorio real, respuestas HTTP simuladas, almacenamiento en memoria y un selector inyectado. Cubren acceso directo, vinculación, nonce vacío o repetido, token repetido, cambio de sujeto, contraseña incorrecta, cuenta inactiva, administrador, cancelación, fallo de vinculación y otro conflicto. Comprueban el Bearer temporal, la ausencia de autenticación parcial, la revocación individual y el destino pendiente según la rama.

Tres casos adicionales verifican el resultado incierto de refresh, la respuesta incompleta y el logout desde AuthNotifier con una renovación detenida en vuelo. La suite previa conserva la cobertura de single-flight, rotación, rechazo 401, reintento GET y exclusiones comerciales.

La prueba del selector usa credenciales sintéticas exclusivamente en test. La compatibilidad con Credential Manager, Google y Mercado Pago en dispositivo queda pendiente.
