# Matriz de Compatibilidad API — DulceGestión Mobile V3.1.0 vs FastAPI V3.5.0

Verificado contra `DulceGestion-Backend-V3.5.0-OpenAPI.json` y `MOBILE_API_INTEGRATION_V3.5.md`.

| Dominio | Endpoint FastAPI V3.5.0 | Uso en Flutter V3.1.0 | Notas de seguridad / contrato |
|---|---|---|---|
| Salud | `GET /health` | `ApiEndpoints.health` | Diagnóstico de disponibilidad |
| Login | `POST /auth/login` | `AuthRepository.login` | Envía `persistent_session: true`; lee `access_token`, `refresh_token`, `session_id`, `perfil` |
| Registro | `POST /auth/register` | `AuthRepository.register` | Contraseña 15–128 caracteres |
| Google Challenge | `POST /auth/google/challenge` | `AuthRepository.requestGoogleChallenge` | Obtiene `nonce` único (TTL 5 min) |
| Google Auth | `POST /auth/google` | `AuthRepository.authenticateWithGoogle` | Envía `{"id_token": ...}`; maneja `200`, `401`, `403`, `409`, `429`, `503` |
| Google Link | `POST /auth/google/link` | `AuthRepository.linkGoogleAccount` | Bearer + `{"id_token": ..., "password": ...}` tras `409` |
| Refresh | `POST /auth/refresh` | `ApiTokenRefreshAdapter.refreshSession` | Single-flight, rotación atómica, nunca reusa token consumido |
| Sesiones | `GET /auth/sessions` | `AuthRepository.listSessions` | Solo campos reales (`id`, `creada`, `ultima_actividad`, `vence`) |
| Revocar sesión | `DELETE /auth/sessions/{session_id}` | `AuthRepository.revokeSession` | Cierra sesión local si revoca la actual |
| Logout global | `POST /auth/logout` | `AuthRepository.logout` | Limpia almacenamiento cifrado y estado Credential Manager |
| Perfil | `GET /auth/me`, `PATCH /auth/me` | `AuthRepository.fetchProfile` / `updateProfile` | Completado de perfil post-Google si falta nombre/apellido |
| Cliente | `POST /mi-perfil` | `AuthRepository.ensureCustomerProfile` | Asegura `cliente_id` para rol `CLIENTE` |
| Cotización | `POST /movil/cotizaciones` | `CheckoutRepository.requestQuotation` | Evalúa `MERCADO_PAGO`, `SPEI` y `CONTRA_ENTREGA` |
| Checkout | `POST /movil/checkout` | `CheckoutRepository.confirmCheckout` | Header obligatorio `Idempotency-Key` (UUID v4) |
| Checkout Pro (crear) | `POST /movil/pedidos/{oid}/checkout-pro` | `CheckoutRepository.checkoutPro(creationKey: ...)` | Header `Idempotency-Key` persistido en `PurchaseJournal` |
| Checkout Pro (consultar) | `GET /movil/pedidos/{oid}/checkout-pro?pago_id=` | `CheckoutRepository.checkoutPro(payment: ...)` | Polling controlado y recuperación tras retorno |
| Seguimiento | `GET /movil/pedidos`, `GET /movil/pedidos/{oid}` | `OrdersRepository` | Fuente de verdad junto con `checkout-pro` |
| Pagos manuales | `GET /pagos/metodos`, `POST /pagos` | Solo SPEI manual | **No se usa** para descubrir disponibilidad de Mercado Pago |

## Despliegue de servidor
- El servidor público `https://cadena-reposteria.onrender.com` debe ejecutar **FastAPI V3.5.0** con `GOOGLE_CLIENT_IDS` y credenciales válidas de Mercado Pago para probar Google Sign-In, refresh tokens y Checkout Pro de punta a punta.
