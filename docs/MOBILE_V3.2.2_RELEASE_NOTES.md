# DulceGestión Mobile V3.2.2+11 — Notas de Versión

**Autor:** Orlando Ezequiel Salazar Cruz  
**Versión anterior:** `3.2.1+10`  
**Versión actual:** `3.2.2+11`  
**Backend compatible:** FastAPI `V3.6.2`

## Cambios Principales
1. **Android Product Flavors (`production` y `staging`):**
   - `production`: `com.dulcegestion.mobile` (`DulceGestión`) -> `https://cadena-reposteria.onrender.com`
   - `staging`: `com.dulcegestion.mobile.staging` (`DulceGestión QA`) -> `https://dulcegestion-staging.onrender.com`
   - Instalación simultánea en el mismo dispositivo Android con almacenamiento, sesiones, carrito y journal independientes.
2. **Aislamiento Estricto de Ambientes (`AppConfig`):**
   - Validación estricta de `APP_ENV`, `API_BASE_URL`, `BuildConfig.FLAVOR_ENV` y `BuildConfig.APPLICATION_ID`.
   - Bloqueo ante `APP_ENV` desconocido, cruces de ambiente, HTTP inseguro o URLs con credenciales.
   - Google OAuth habilitado únicamente en `production` (deshabilitado en `staging`).
3. **Financial Recovery Journal (`financial_recovery_journal.dart`):**
   - Persistencia segura antes de cada `POST` financiero mutable, aislada por ambiente, URL y cuenta.
   - Nunca persiste PAN, CVV, tokens de tarjeta, Access Token ni contraseñas.
4. **Recuperación V3.6.2 (`ApiPaymentGatewayAdapter`):**
   - Integración de `GET /movil/pedidos/{oid}/pagos-nativos/recuperacion` con `Idempotency-Key`.
   - Integración de `GET /movil/cartera/tarjetas/recuperacion` con `Idempotency-Key`.
5. **Identificación Visual de Staging (`StagingEnvironmentBanner`):**
   - Aviso discreto `STAGING · SANDBOX` en flujos financieros QA; oculto en `production`.
