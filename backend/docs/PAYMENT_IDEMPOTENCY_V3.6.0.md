# Idempotencia y recuperación

Flutter crea un UUID por autorización de compra y otro por consentimiento de registro. Conserva la asociación local entre UUID y pedido antes de enviar. La identidad del usuario, el pedido, la marca, el tipo y el UUID de tarjeta local delimitan la intención. PostgreSQL confirma el intento antes del envío externo. El diario del intento nativo conserva únicamente total_amount, referencia y clave de Orders. El token viaja en el POST inicial y se descarta.

Si la respuesta se pierde, repetir el mismo UUID recupera el intento. Un nuevo UUID no permite eludir el pago activo. La conciliación consulta por identificador persistido o busca una coincidencia única por referencia comercial y ventana temporal. Verifica el detalle autenticado. Cero coincidencias, varias coincidencias o una identidad incompatible requieren revisión. El operador conserva el intento abierto y contrasta referencia, importe, moneda, vendedor y aplicación. Evite crear otra order o hacer reembolsos durante la investigación.

Para altas de tarjetas, una inscripción abierta bloquea altas adicionales dentro de la misma cartera. Un alta sin identificador confirmado requiere comprobación administrativa con el proveedor. Los últimos cuatro dígitos y el correo por sí solos no permiten resolver identidad.

## Procedimiento administrativo

1. Identificar el pago local y el comercio en el ambiente correspondiente. Consultar primero el estado actual y las incidencias. Conservar la referencia comercial y el identificador de correlación en el expediente. Excluir tokens, challenge y cuerpos HTTP.
2. En un entorno autorizado, ejecutar `python -m scripts.reconcile_mobile_payment --pago-id ID_LOCAL`. El proceso usa el producto persistido para verificar la respuesta. El argumento es el ID interno de pago. Para esta modalidad de ejecución se consulta al proveedor sin emitir un POST de creación.
3. Revisar la salida financiera, el pedido, la reserva y, si corresponde, el ticket. Los eventos administrativos se consultan con GET /administracion/pagos/mercado-pago/eventos. Una referencia ajena, varios resultados o importes divergentes dejan la operación en revisión. Registrar la resolución con el flujo administrativo existente solo cuando se cuente con evidencia.
4. Si la inscripción de tarjeta ya obtuvo una referencia externa pero falló su verificación, repetir la solicitud con la misma clave recupera esa referencia mediante GET. Cuando se pierde la respuesta antes de obtenerla, el alta sigue bloqueada. Para una baja incierta, repetir DELETE verifica al cliente y consulta el listado oficial completo. Una consulta fallida conserva la incertidumbre.

La CLI permite recuperar pagos. Para altas de cliente o tarjeta sin referencia externa, la versión requiere investigación humana con el proveedor y no incluye una operación administrativa que fuerce un vínculo de identidad.
