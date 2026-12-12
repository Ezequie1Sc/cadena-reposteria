# Contexto Financiero y Recuperación — V3.6.2

## Contexto persistido
Todos los intentos nuevos (tanto `CHECKOUT_PRO` como `CHECKOUT_API`) persisten en `gestion_interna.intentos_mp.solicitud_orden["contexto"]`:
```json
{"comercio": 123456789, "aplicacion": 9000000000000002, "ambiente": "test"}
```
- Se persiste **antes** de cualquier llamada HTTP externa.
- Nunca almacena secretos (`Access Token`, `Webhook Secret` ni tokens temporales de tarjeta).
- No puede ser alterado por entradas de Flutter ni durante recuperación.

## Recuperación sin token temporal
- `GET /movil/pedidos/{oid}/pagos-nativos/recuperacion` (header `Idempotency-Key` original).
- `GET /movil/cartera/tarjetas/recuperacion` (header `Idempotency-Key` original).
- Funciona aunque la creación de nuevos pagos esté suspendida o restringida por QA allowlist.
- Si un intento histórico nativo no tiene contexto o su contexto no coincide con el perfil activo, se bloquean nuevas acciones financieras (`409` / `404` según ruta) y se deriva a revisión sin crear cobros nuevos.
- Intentos históricos de Checkout Pro sin `contexto` se concilian en modo lectura usando el perfil Pro compatible y validando `collector_id`, importe, moneda y referencia.
