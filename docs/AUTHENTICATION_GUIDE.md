# Guía de Autenticación y Seguridad de Sesión

1. **Registro (`POST /auth/register`)**: Crea exclusivamente usuarios con rol `CLIENTE` (`rol_id = 3`). Exige `password` de 15 a 128 caracteres según `app/modules/auth/identity.py`. Tras 201, inicia sesión automáticamente.
2. **Inicio de sesión (`POST /auth/login`)**: Envía `identifier` y `password`, obtiene `access_token` y `perfil`. Valida `perfil.isClient`; si el usuario es `ADMINISTRADOR` o `EMPLEADO`, revoca la sesión y limpia el almacenamiento seguro.
3. **Aseguramiento de perfil legado**: Si `perfil.cliente_id == null`, invoca `POST /mi-perfil`.
4. **Almacenamiento seguro**: El JWT se guarda en `FlutterSecureStorage` (Android EncryptedSharedPreferences / iOS Keychain). Nunca se almacenan contraseñas ni se imprimen tokens.
5. **Expiración / Revocación (HTTP 401)**: `AuthInterceptor` emite en `sessionExpiredControllerProvider`, limpia los datos privados y redirige a `/login`.
6. **Cambio de contraseña (`POST /auth/cambiar-contrasena`)**: El backend incrementa `session_version`, por lo que la app cierra sesión local y solicita nuevo acceso.
