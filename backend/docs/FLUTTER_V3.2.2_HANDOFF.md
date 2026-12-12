# Handoff Flutter V3.2.2 — Contrato Backend V3.6.2

## Endpoints públicos (sin cambios de ruta ni breaking changes)

| Método | Ruta | Headers | Descripción |
|---|---|---|---|
| `GET` | `/movil/pagos/capacidades` | `Authorization: Bearer <jwt>` | Devuelve capacidades efectivas para el usuario autenticado y `public_key` exclusivamente de `MP_NATIVE_PUBLIC_KEY` cuando `pagos_nativos` o `tarjetas_guardadas` estén activos. |
| `POST` | `/movil/pedidos/{oid}/pagos-nativos` | `Authorization`, `Idempotency-Key` (UUID), `Content-Type: application/json` (≤ 4096 B) | Crea pago nativo con tarjeta nueva o guardada (`token`, `marca`, `tipo`, `tarjeta_id?`). |
| `GET` | `/movil/pedidos/{oid}/pagos-nativos/{pid}` | `Authorization` | Consulta estado financiero y comercial del intento. |
| `GET` | `/movil/pedidos/{oid}/pagos-nativos/recuperacion` | `Authorization`, `Idempotency-Key` (UUID original) | Recupera operación tras cierre de app, pérdida de red o timeout **sin reenviar token temporal**. |
| `GET` | `/movil/cartera/tarjetas` | `Authorization` | Lista tarjetas activas verificadas del usuario. |
| `POST` | `/movil/cartera/tarjetas` | `Authorization`, `Idempotency-Key` (UUID), `Content-Type: application/json` (≤ 4096 B) | Registra tarjeta (`token`, `consentimiento: true`) como operación independiente del pago. |
| `GET` | `/movil/cartera/tarjetas/recuperacion` | `Authorization`, `Idempotency-Key` (UUID original) | Recupera alta de tarjeta interrumpida. |
| `PUT` | `/movil/cartera/tarjetas/{card_id}/predeterminada` | `Authorization` | Marca tarjeta activa vigente como predeterminada. |
| `DELETE` | `/movil/cartera/tarjetas/{card_id}` | `Authorization` | Elimina tarjeta de la cartera. |

## Reglas obligatorias para Flutter V3.2.2
- Inicializar el SDK Android únicamente con la `public_key` entregada por `GET /movil/pagos/capacidades`.
- Nunca enviar PAN ni CVV al backend; nunca almacenar tokens temporales en disco ni en logs.
- Conservar el `Idempotency-Key` (UUID) mientras una operación esté en vuelo para invocar `/recuperacion` en caso de timeout o cierre de app.
- Distinguir `estado` financiero (`PENDIENTE`, `EN_PROCESO`, `APROBADO`, `RECHAZADO`, `CANCELADO`, `VENCIDO`) de `estado_pedido`, `estado_reserva` y `accion` (`CONSULTAR`, `FINALIZAR`, `REVISION`). No mostrar compra exitosa cuando `accion == "REVISION"` u `operacion_incierta == true`.
- `autenticacion_adicional` devuelve `"NO_DISPONIBLE"` hasta completar homologación 3DS 2.0 en Android.
- **Códigos HTTP relevantes:** `401/403` (sesión/permisos), `404` (recurso no encontrado), `409` (operación incompatible/contexto en revisión), `413` (>4096 B), `415` (no JSON), `422` (esquema inválido), `429` (rate limit), `503` (capacidad deshabilitada, fuera de QA allowlist o proveedor incierto).
