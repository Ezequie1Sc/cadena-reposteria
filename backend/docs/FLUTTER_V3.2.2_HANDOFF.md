# Recuperación desde Flutter V3.2.2

Persista oid, tipo de operación y clave UUID asociados a la sesión antes de enviar. Tras reinicio, use el GET correspondiente sin token de tarjeta ni pid. Lea [el contrato de pagos](NATIVE_PAYMENT_RECOVERY_V3.6.1.md) y [el contrato de altas](CARD_ENROLLMENT_RECOVERY_V3.6.1.md).

Ejemplos ficticios de respuestas:

```json
{"estado_intento":"APROBADO","operacion_incierta":false,"pago_id":51,"estado":"APROBADO","estado_pedido":"CONFIRMADO","estado_reserva":"APLICADA","accion":"FINALIZAR","moneda":"MXN","importe":"125.00","puede_reintentar":false,"registro_tarjeta":"OPERACION_INDEPENDIENTE"}
```
```json
{"estado_intento":"EN_PROCESO","operacion_incierta":false,"pago_id":52,"estado":"EN_PROCESO","estado_pedido":"PENDIENTE","estado_reserva":"ACTIVA","accion":"CONSULTAR","moneda":"MXN","importe":"125.00","puede_reintentar":false,"registro_tarjeta":"OPERACION_INDEPENDIENTE"}
```
```json
{"estado_intento":"CONCILIACION","operacion_incierta":true,"pago_id":53,"estado":"PENDIENTE","estado_pedido":"PENDIENTE","estado_reserva":"ACTIVA","accion":"REVISION","moneda":"MXN","importe":"125.00","puede_reintentar":false,"registro_tarjeta":"OPERACION_INDEPENDIENTE"}
```
```json
{"detail":"Intento no encontrado"}
```
```json
{"detail":"No se pudo validar la autenticación"}
```
```json
{"accion":"FINALIZAR","estado":"CONFIRMADA","tarjeta":{"id":"10000000-0000-4000-8000-000000000001","tarjeta_sdk":"syntheticCard","marca":"visa","ultimos_cuatro":"1234","mes":12,"anio":2090,"predeterminada":false,"estado":"ACTIVA"}}
```
```json
{"accion":"REVISION","estado":"INCIERTA","tarjeta":null}
```

CONSULTAR permite sondeo con espera progresiva. FINALIZAR detiene el sondeo y presenta el estado del pedido. REVISION conserva el identificador y abre seguimiento. Un nuevo pago requiere puede_reintentar=true, acción expresa del usuario, token nuevo y UUID nuevo. Un 404 tras una desconexión mantiene el seguimiento con la clave original. Un challenge deriva a revisión. La inscripción fallida tiene seguimiento independiente de la confirmación comercial.

La implementación y la recuperación fueron validadas en PostgreSQL 18.6 aislado:
1,883 pruebas aprobadas, cero omisiones. Estos resultados no sustituyen la homologación
Android 3DS ni los ensayos externos con tarjetas de prueba y webhook real.
