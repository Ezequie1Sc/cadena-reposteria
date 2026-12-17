# Reporte de Seguridad Móvil

## Controles implementados
- **Cero secretos en cliente**: No existen claves de Supabase, PostgreSQL, JWT, Resend ni keystores en código o `--dart-define`.
- **TLS estricto**: `android:usesCleartextTraffic="false"` y verificación de certificados TLS activa en Dio.
- **Protección de token por origen**: `AuthInterceptor` solo adjunta `Authorization: Bearer` a solicitudes cuyo esquema, host y puerto coinciden con `AppConfig.apiBaseUrl` (nunca hacia servidores externos de imágenes).
- **Almacenamiento cifrado**: JWT y llaves de idempotencia pendientes en `FlutterSecureStorage`; `android:allowBackup="false"`.
- **Exclusividad de rol cliente**: Bloqueo en cliente de roles administrativos y de empleados (`rol_id != 3`).
- **Aritmética monetaria exacta**: `Money` en centavos enteros.

## Pendientes antes de producción en tiendas
- Confirmar firma de producción (`android/key.properties` fuera de Git).
- Implementar flujo real de eliminación de cuenta en backend (requisito obligatorio de Google Play y Apple App Store).
- Verificar políticas RLS y rate-limiting en Render/Supabase con pruebas controladas.
