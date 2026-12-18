# Matriz de Integración API (FastAPI V3.2)

| Funcionalidad | Pantalla | Método | Endpoint | Auth | Solicitud | Respuesta | Implementación | Validación | Limitaciones |
|---|---|---|---|---|---|---|---|---|---|
| Registro cliente | Crear cuenta | POST | `/auth/register` | No | `nombre, apellido, email, password(15-128), telefono?` | `CustomerRegistrationResponse` | Implementado | Pendiente SDK local | Sin verificación email |
| Iniciar sesión | Iniciar sesión | POST | `/auth/login` | No | `identifier, password` | `access_token, token_type, perfil` | Implementado | Pendiente SDK local | Solo `rol_id == 3` |
| Perfil actual | Splash / Perfil | GET | `/auth/me` | Sí (JWT) | — | `SessionProfile` | Implementado | Pendiente SDK local | — |
| Asegurar perfil cliente | AuthNotifier | POST | `/mi-perfil` | Sí (JWT) | — | `CustomerResponse` | Implementado | Pendiente SDK local | Para cuentas legado |
| Editar perfil | Editar perfil | PATCH | `/auth/me` | Sí (JWT) | `nombre, apellido, telefono?` | `SessionProfile` | Implementado | Pendiente SDK local | — |
| Cambiar contraseña | Seguridad | POST | `/auth/cambiar-contrasena` | Sí (JWT) | `password_actual, password` | `204` | Implementado | Pendiente SDK local | Revoca sesiones activas |
| Cerrar sesión | Perfil | POST | `/auth/logout` | Sí (JWT) | — | `204` | Implementado | Pendiente SDK local | — |
| Listar sucursales | Inicio / Sucursales | GET | `/sucursales` | Sí (JWT) | `solo_activos=true` | `BranchListResponse` | Implementado | Pendiente SDK local | — |
| Sucursales cercanas | BranchesRepository | GET | `/sucursales-cercanas` | Sí (JWT) | `latitud, longitud, limit` | `list[NearbyBranch]` | Implementado | Pendiente SDK local | Distancia geodésica |
| Categorías | Inicio / Catálogo | GET | `/categorias` | Sí (JWT) | `solo_activos=true` | `CategoryListResponse` | Implementado | Pendiente SDK local | — |
| Catálogo por sucursal | Inicio / Catálogo | GET | `/movil/sucursales/{id}/catalogo` | Sí (JWT) | `limit, offset` | `list[ProductAvailable]` | Implementado | Pendiente SDK local | Solo stock > 0 |
| Detalle producto | Detalle producto | GET | `/productos/{id}` | Sí (JWT) | — | `ProductResponse` | Implementado | Pendiente SDK local | — |
| Domicilios CRUD | Mis direcciones | GET/POST/PUT/DELETE | `/mis-domicilios[/{id}]` | Sí (JWT) | `Address` | `AddressRow` / `204` | Implementado | Pendiente SDK local | Requiere lat/lng |
| Cotizar pedido | Checkout | POST | `/movil/cotizaciones` | Sí (JWT) | `QuoteRequest` | `Quotation` | Implementado | Pendiente SDK local | 503 si falta OSRM |
| Confirmar checkout | Checkout | POST | `/movil/checkout` | Sí (JWT + `Idempotency-Key`) | `cotizacion_id` | `{pedido_id}` | Implementado | Pendiente SDK local | 409 si vence cotización |
| Registrar pago SPEI | Instrucciones SPEI | POST | `/pagos` | Sí (JWT + `Idempotency-Key`) | `pedido_id, metodo=SPEI, monto, referencia` | `PaymentResponse` | Implementado | Pendiente SDK local | Validación manual |
| Listar pedidos móvil | Mis pedidos | GET | `/movil/pedidos` | Sí (JWT) | `activos, limit, offset` | `list[Tracking]` | Implementado | Pendiente SDK local | — |
| Seguimiento pedido | Detalle pedido | GET | `/movil/pedidos/{id}` | Sí (JWT) | — | `Tracking` | Implementado | Pendiente SDK local | Sin GPS/ETA/push |
| Cancelar pedido | Detalle pedido | POST | `/mis-pedidos/{id}/cancelar` | Sí (JWT) | — | `OrderResponse` | Implementado | Pendiente SDK local | Solo en estado pendiente |
| Ver ticket comercial | Ticket | GET | `/tickets/{id}` | Sí (JWT) | — | `TicketResponse` | Implementado | Pendiente SDK local | No es CFDI |

## Pagos nativos y cartera digital · Mobile 3.3.0+16 ↔ OpenAPI 3.6.5 (verificado contra `4b17c3e`)

K = `Idempotency-Key` (UUID v4 de la intención). C = `X-Financial-Context` (64 hex persistido). Todas las rutas requieren JWT de cliente y llevan `financialGeneration`.

| Funcionalidad | Método | Endpoint | Encabezados | Cuerpo | Respuesta | Estado 3.3.0 |
|---|---|---|---|---|---|---|
| Capacidades | GET | `/movil/pagos/capacidades` | — | — | `PaymentCapabilities` | Solo `3DS_2_0` exacto habilita el desafío; otro valor bloquea el pago nativo |
| Contexto financiero | GET | `/movil/pagos/contexto` | — | — | `FinancialContext` | Antes de cada pago, alta y reemplazo |
| Pago nativo | POST | `/movil/pedidos/{oid}/pagos-nativos` | K, C | `CardPayment` | `NativePayment` | Sin cambios funcionales |
| Recuperar pago | GET | `/movil/pedidos/{oid}/pagos-nativos/recuperacion` | K | — | `RecoveredPayment` | 404 → REC-01; 409 → revisión; `CHALLENGE_PENDIENTE` reconocido |
| Consultar pago | GET | `/movil/pedidos/{oid}/pagos-nativos/{pid}` | — | — | `NativePayment` | Sin cambios |
| Resolver pago (REC-01) | POST | `/movil/pedidos/{oid}/pagos-nativos/resolucion` | K, C | sin cuerpo | `Resolution` | **Nuevo en uso**: cotejo estricto y consentimiento |
| Desafío 3DS | POST | `/movil/pedidos/{oid}/pagos-nativos/{pid}/3ds` | K | sin cuerpo | 200 `text/html` / 204 / JSON de error | **Nuevo**: clasificación estricta; vista aislada solo en `staging`; hoy 503 (`MOBILE_VALIDATED=False`) |
| Alta de tarjeta | POST | `/movil/cartera/tarjetas` | K, **C** | `CardEnrollment` | `SavedCard` | **Corregido**: sin C el Sandbox respondía 409 |
| Recuperar alta | GET | `/movil/cartera/tarjetas/recuperacion` | K | — | `EnrollmentRecovery` | `SIN_ENVIO_TARJETA` y `ELIMINADA` finalizan sin tarjeta; 404 → REC-01 |
| Resolver alta (REC-01) | POST | `/movil/cartera/tarjetas/resolucion` | K, C | sin cuerpo | `Resolution` | **Nuevo en uso**: exige `pedido_id`, `importe` y `moneda` nulos |
| Listar tarjetas | GET | `/movil/cartera/tarjetas` | — | — | `list[SavedCard]` | Sin cambios |
| Predeterminada | PUT | `/movil/cartera/tarjetas/{id}/predeterminada` | — | — | `SavedCard` | Sin cambios |
| Eliminar tarjeta | DELETE | `/movil/cartera/tarjetas/{id}` | — | — | 204 | Sin cambios |

Webhooks (`/webhooks/mercado-pago/checkout-api`) y HMAC son exclusivos del backend; la app nunca los invoca.
