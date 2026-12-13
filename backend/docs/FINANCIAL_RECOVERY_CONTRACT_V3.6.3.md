# Contrato financiero · Flutter 3.2.4+13

Todas las rutas requieren Authorization Bearer de cliente. HTTPS en entornos remotos. Leer GET /movil/pagos/capacidades y comprobar la capacidad específica antes de capturar. GET /movil/pagos/contexto entrega un identificador opaco de 64 caracteres hexadecimales. Persistirlo junto con origen, cuenta, ambiente, operación, pedido, total esperado y UUID v4 antes de enviar. Nunca reconstruir el contexto de un journal antiguo desde el perfil del día.

| Método y ruta | Entrada | 200 |
|---|---|---|
| GET /movil/pagos/contexto | Sin cuerpo | FinancialContext |
| POST /movil/pedidos/{oid}/pagos-nativos | K, C, CardPayment | NativePayment |
| GET /movil/pedidos/{oid}/pagos-nativos/recuperacion | K | RecoveredPayment |
| GET /movil/pedidos/{oid}/pagos-nativos/{pid} | IDs positivos | NativePayment |
| POST /movil/pedidos/{oid}/pagos-nativos/resolucion | K, C, sin cuerpo | Resolution |
| POST /movil/cartera/tarjetas | K, C, CardEnrollment | SavedCard |
| GET /movil/cartera/tarjetas/recuperacion | K | EnrollmentRecovery |
| POST /movil/cartera/tarjetas/resolucion | K, C, sin cuerpo | Resolution |

K es Idempotency-Key con el UUID original. C es X-Financial-Context con el valor persistido. C obligatorio en resoluciones y requerido por la integración nueva en creaciones. El servidor acepta creaciones antiguas sin C por compatibilidad. Enviar Content-Type application/json únicamente con cuerpo. Los dos cuerpos de creación admiten hasta 4096 bytes. Token opaco alfanumérico ASCII de 16 a 256 caracteres, nunca puramente numérico. tarjeta_id opcional es el UUID interno de tarjeta guardada. Consultar los esquemas exactos en [OpenAPI completo](openapi.json).

## Ejemplos sintéticos independientes

```json
{"contexto":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}
```

```http
POST /movil/pedidos/45/pagos-nativos/resolucion HTTP/1.1
Authorization: Bearer <sesion>
Idempotency-Key: 186f2444-caf3-49b6-b303-daa973da965a
X-Financial-Context: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
Content-Length: 0
```

```json
{"contexto":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","clave":"186f2444-caf3-49b6-b303-daa973da965a","pedido_id":45,"estado":"CERRADA_SIN_ENVIO","accion":"SOLICITAR_CONSENTIMIENTO","puede_reintentar":true,"importe":"20.00","moneda":"MXN"}
```

```json
{"contexto":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","clave":"228eda99-f9d5-4162-9fce-ff099fab5a8b","pedido_id":null,"estado":"CERRADA_SIN_ENVIO","accion":"SOLICITAR_CONSENTIMIENTO","puede_reintentar":true,"importe":null,"moneda":null}
```

Pago con tarjeta nueva y respuesta de recuperación tras aprobación. La respuesta directa omite estado_intento y operacion_incierta.

```json
{"token":"syntheticPaymentExample","marca":"visa","tipo":"credit_card","tarjeta_id":null}
```
```json
{"pago_id":75,"estado":"APROBADO","estado_pedido":"CONFIRMADO","estado_reserva":"APLICADA","accion":"FINALIZAR","moneda":"MXN","importe":"20.00","puede_reintentar":false,"registro_tarjeta":"OPERACION_INDEPENDIENTE","estado_intento":"APROBADO","operacion_incierta":false}
```

Alta y resultado recuperado. La respuesta directa es el objeto tarjeta.

```json
{"token":"syntheticWalletExample","consentimiento":true}
```
```json
{"accion":"FINALIZAR","estado":"CONFIRMADA","tarjeta":{"id":"bcbc670c-a82b-4037-9f94-b0a02a8983db","tarjeta_sdk":"fixtureCard","marca":"visa","ultimos_cuatro":"1234","mes":12,"anio":2090,"predeterminada":false,"estado":"ACTIVA"}}
```
```json
{"accion":"REVISION","estado":"INCIERTA","tarjeta":null}
```

## Errores

401 requiere renovar autenticación. 403 impide operar. 404 indica referencia no accesible. 409 indica conflicto, historial o revisión. 413/415/422 requieren corregir entrada sin reenviar una creación incierta. 429 requiere respetar Retry-After. 503, 5xx, desconexión y timeout conservan el bloqueo. No decidir con el texto de detail. Un 409 concurrente puede incluir codigo. Ejemplo de validación financiera

```json
{"detail":"Solicitud financiera inválida"}
```

El cierre tiene una cuota conjunta de 12 solicitudes por usuario en 60 segundos. Un 200 de resolución solo permite solicitar consentimiento después de cotejar todos los campos. No acredita, cancela ni reembolsa un pago. Ver la [matriz móvil](MOBILE_INTEGRATION_V3.6.3.md).
