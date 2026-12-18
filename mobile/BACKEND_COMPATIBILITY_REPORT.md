# Informe de Compatibilidad con Backend FastAPI — V3.0.1 Editorial

**Backend objetivo:** FastAPI V3.4.0 (PostgreSQL + Supabase)  
**Estado de compatibilidad:** 100 % preservada. No se modificó ningún archivo del backend, ni la base de datos, ni los contratos JSON.

## 1. Contratos Preservados
- **Autenticación y perfil**: inicio de sesión con credenciales reales, persistencia segura de JWT mediante `flutter_secure_storage`, manejo de expiración/401 y cierre de sesión con limpieza de credenciales.
- **Sucursales y catálogo dinámico**: lectura de sucursales activas (Pastelería Don Pacho, Pastelería La Esquina y demás sucursales registradas), categorías dinámicas sin IDs hardcodeados y productos con existencias y precios reales en MXN.
- **Direcciones y entregas**: registro y edición de domicilios con punto de entrega opcional mediante GPS, mapa o búsqueda de dirección, sin coordenadas ficticias.
- **Checkout, cotizaciones y pagos**: modalidades `RECOGIDA` y `DOMICILIO`, cotizaciones con vigencia controlada, métodos habilitados dinámicamente por el backend (`MERCADO_PAGO`, `SPEI`, `CONTRA_ENTREGA`), conciliación financiera contra el servidor y cancelación autorizada de pedidos conservando los identificadores originales del backend.

## 2. Funcionalidades Deliberadamente Deshabilitadas
- **Google Sign-In (`AppConfig.supportsGoogleSignIn = false`)**: deshabilitado mientras el backend no exponga un endpoint OAuth real (p. ej. intercambio de `idToken` OIDC por JWT del backend). `UnsupportedGoogleSignInAdapter.authenticate()` devuelve un `Future` rechazado con `AppException(AppErrorType.forbidden)` sin simular inicios de sesión.
- **Refresh Tokens (`AppConfig.supportsRefreshTokens = false`)**: contrato `TokenRefreshAdapter` preparado sin activarse hasta que el backend implemente y confirme rotación/revocación de refresh tokens.

## 3. Requisitos Futuros para Habilitación
1. **Google Sign-In**: implementar verificación de firma OIDC en FastAPI, vinculación/creación de cliente y emisión de JWT estándar; luego implementar un `GoogleSignInAdapter` real detrás del feature flag.
2. **Refresh Tokens**: exponer endpoint seguro de renovación y revocación en FastAPI y sustituir `UnsupportedTokenRefreshAdapter` por la implementación real conectada al interceptor de Dio.
