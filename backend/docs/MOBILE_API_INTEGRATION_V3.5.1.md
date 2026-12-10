# Integración de Flutter V3.1.2 con el candidato de checkout

Guardar la operación en curso por cuenta, cotización, pedido y pago. Una compra nueva comienza con una cotización nueva y sus propias claves. Al volver a iniciar la app, recuperar únicamente el pedido elegido por ese cliente. Usar `Authorization: Bearer <token>` en el flujo y `Content-Type: application/json` cuando haya cuerpo.

1. Enviar `POST /movil/cotizaciones` con el carrito. Ejemplo de retiro: `{"modalidad":"RECOGIDA","metodo":"MERCADO_PAGO","sucursal_id":1,"productos":[{"producto_id":1,"cantidad":1}]}`. El servidor determina la oferta. El catálogo manual de pagos no sustituye a esta cotización.
2. Confirmar mediante `POST /movil/checkout` con `{"cotizacion_id":1}` y una `Idempotency-Key` persistida para esa compra. Guardar el pedido devuelto. Si se pierde la respuesta, repetir la misma solicitud y clave.
3. Enviar `POST /movil/pedidos/{oid}/checkout-pro` con otra `Idempotency-Key` propia del checkout y cuerpo `{}`. Guardar el pago de la respuesta. Ante desconexión, volver al mismo pedido. Consultar `GET /movil/pedidos/{oid}/checkout-pro?pago_id={pago_id}`. Cuando todavía se desconozca el pago, omitir el parámetro de consulta exclusivamente para ese pedido.
4. Ante 404, comprobar cuenta y pedido. Si se consultó un pago explícito y no pertenece al pedido, descartar esa asociación local. Si el pedido es correcto y todavía no tiene intento, iniciar con el POST y la clave guardada. Un 401 requiere renovar sesión, un 403 revisar permisos y un 409 actualizar el estado del pedido. Ante un 429 respetar Retry-After. Un 503 o timeout conserva la incertidumbre.
5. `GET /movil/pedidos/{oid}` consulta el estado comercial. El retorno desde Mercado Pago solo inicia la comprobación. Mostrar pago aprobado únicamente con `estado=APROBADO` confirmado por el backend.

| Acción | Comportamiento móvil |
|---|---|
| ABRIR_CHECKOUT | Abrir checkout_url por acción del comprador. Permitir reabrir mientras el backend siga ofreciendo el enlace. Tras regresar, consultar el estado sin volver a abrir automáticamente. |
| RECUPERAR_CHECKOUT | Detener el polling repetitivo y ofrecer recuperar con el POST del mismo pedido y clave. Serializar llamadas. Tras un error repetido, mantener el intento y permitir retomarlo más tarde. |
| CONSULTAR | Pago en proceso. Consultar con espera creciente y detener al salir de pantalla. |
| FINALIZAR | Detener el polling y presentar el estado financiero recibido. Rechazado, cancelado, vencido y reembolsado requieren mensajes distintos. |
| RESERVA_VENCIDA | Detener apertura y reintentos. Informar que venció la reserva y que el resultado financiero se consulta por separado. |
| REVISION | Detener apertura y nuevos intentos para ese pedido. Mostrar que requiere conciliación. |

Aplicar accion antes de decidir la navegación. El backend prioriza una incidencia financiera abierta (REVISION), luego un pago financiero terminal (FINALIZAR). Para pagos abiertos, un intento en CONCILIACION o una reserva cerrada devuelve REVISION. Si venció el plazo devuelve RESERVA_VENCIDA; si el pago está EN_PROCESO devuelve CONSULTAR. En los demás casos, una URL válida permite ABRIR_CHECKOUT, una URL persistida inválida requiere REVISION y la ausencia de URL permite RECUPERAR_CHECKOUT. Tras un 503 consultar por GET para obtener la decisión vigente. Con REVISION y APROBADO mostrar «Pago recibido, pedido en revisión» y detener la verificación automática. La confirmación comercial requiere estado_pedido=CONFIRMADO.

estado_reserva distingue ACTIVA, VENCIDA (plazo cumplido antes del cierre), CERRADA y APLICADA. estado es financiero; estado_checkout conserva los estados técnicos e históricos de la integración. Mostrar por separado el pedido y su reserva cuando un pago siga pendiente después de la liberación de stock.

RECUPERAR_CHECKOUT autoriza retomar el intento existente, siempre con su clave original. Si una persona elige intentar de nuevo después de un rechazo definitivo del proveedor, FINALIZAR termina el intento anterior. El POST puede aceptar un intento comercial distinto con otra clave únicamente si el pedido sigue PENDIENTE, la reserva sigue ACTIVA, el intento anterior está rechazado y no hay un pago activo ni una revisión. El backend revalida esas condiciones. Una compra independiente comienza con otra cotización. Con REVISION, RESERVA_VENCIDA o un timeout, preservar los identificadores y evitar una nueva creación.

El backend admite HTTPS con las autoridades exactas `www.mercadopago.com.mx` y `www.mercadopago.com`. Rechaza credenciales embebidas, puertos explícitos, espacios y controles. La app debe usar la URL devuelta completa y conservar su query. Nunca construirla a partir del ID ni utilizar URLs de retorno como enlace de pago.

## Respuestas capturadas con proveedor simulado

La prueba `test_recover_known_order_without_recreating` ejecutó los endpoints contra una reserva sintética. Los dos mensajes corresponden al mismo pago. El segundo enlace es una fixture.

```json
{"pago_id":1,"estado":"PENDIENTE","estado_checkout":"CREANDO","estado_pedido":"PENDIENTE","estado_reserva":"ACTIVA","checkout_url":null,"vence":"2026-12-10T07:44:32.523581","accion":"RECUPERAR_CHECKOUT"}
```

```json
{"pago_id":1,"estado":"PENDIENTE","estado_checkout":"PENDIENTE","estado_pedido":"PENDIENTE","estado_reserva":"ACTIVA","checkout_url":"https://www.mercadopago.com.mx/checkout/v1/redirect","vence":"2026-12-10T07:44:32.523581","accion":"ABRIR_CHECKOUT"}
```
