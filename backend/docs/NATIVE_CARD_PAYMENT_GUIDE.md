> Para la candidata 3.6.3 consultar [la guía vigente](MOBILE_INTEGRATION_V3.6.3.md). El contenido anterior se conserva como referencia histórica.

# Pago nativo de un pedido

Consultar las capacidades utilizando la sesión del cliente. Con pagos_nativos=false mantener el flujo alojado disponible. El contrato local de POST /movil/pedidos/{oid}/pagos-nativos recibe Authorization Bearer e Idempotency-Key UUID. El servidor obtiene el precio, moneda, reserva y cliente. Los campos de precio enviados en el cuerpo producen 422.

Ejemplo sintético de cuerpo: {"marca":"visa","tipo":"credit_card","token":"syntheticUniqueCardToken123"}. Para la tarjeta guardada se añade tarjeta_id, el UUID local. Una consulta posterior usa GET /movil/pedidos/{oid}/pagos-nativos/{pid}. Una respuesta puede contener {"pago_id":42,"estado":"APROBADO","estado_pedido":"CONFIRMADO","estado_reserva":"APLICADA","accion":"FINALIZAR","moneda":"MXN","importe":"120.00","puede_reintentar":false,"registro_tarjeta":"OPERACION_INDEPENDIENTE"}.

Si el comprador solicita guardar la tarjeta, obtener consentimiento y un segundo token de inscripción. Ejecutar POST /movil/cartera/tarjetas con otra clave. Si falla ese registro, conservar el resultado del pago y mostrar que la tarjeta sigue sin confirmar.
