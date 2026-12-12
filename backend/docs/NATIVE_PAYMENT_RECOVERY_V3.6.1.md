# Recuperar el pago de un pedido

Envíe GET /movil/pedidos/{oid}/pagos-nativos/recuperacion con el bearer de sesión e Idempotency-Key UUID del POST original. El backend consulta su diario local. La clave se busca por usuario y operación. La venta vincula el intento con el pedido y su propietario. Los nuevos registros conservan comercio, aplicación y ambiente en el JSON privado de solicitud.

RecoveredPayment incluye los campos de NativePayment, el estado local del intento en estado_intento y el indicador operacion_incierta. CREANDO puede significar que la creación está en curso o que el proceso se interrumpió después de reservar. CONSERVAR la clave permite consultar el mismo intento tras recibir el webhook. CONCILIACION mantiene la revisión abierta. CHALLENGE_PENDIENTE señala autenticación adicional sin continuación Android homologada.

Consulte el estado comercial aun cuando el pago figure aprobado. Un 409 con clave desconocida puede señalar otra operación del pedido. Un 404 solo describe la visibilidad en el instante de lectura, incluso si el POST original sigue sin confirmar su transacción local. Conserve la clave y vuelva a consultar. Para históricos cuya procedencia quedó sin registrar, el servidor requiere revisión.
