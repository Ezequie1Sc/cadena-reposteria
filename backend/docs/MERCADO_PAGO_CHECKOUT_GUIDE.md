# Diagnóstico de Checkout Pro

Desde V3.5.1, la recuperación posterior a una respuesta perdida busca por referencia y consulta el recurso oficial. El vencimiento conserva el estado financiero incierto y registra la conciliación. Consultar la [guía operativa vigente](MERCADO_PAGO_RECOVERY_GUIDE.md) y el [contrato de Flutter V3.1.2](MOBILE_API_INTEGRATION_V3.5.1.md).

La implementación crea una order de Checkout Pro México con tipo online y procesamiento manual. Conserva una clave de idempotencia y el cuerpo de la solicitud para recuperar la misma operación. Una order válida devuelve checkout_url. Los intentos históricos basados en preferencias conservan su ruta de recuperación mediante init_point. [Referencia de Mercado Pago](https://www.mercadopago.com.mx/developers/es/docs/checkout-pro-orders/create-order)

La bandera deshabilitada provoca 503 al iniciar checkout. Para aislar el fallo observado en el teléfono registra, sin cuerpos sensibles, el código HTTP del POST, si checkout_url estaba presente, si el sistema operativo abrió la URL y el estado obtenido al regresar. Comprueba la bandera efectiva del servidor que atiende al dispositivo. La selección local en el IDE por sí sola no identifica ese servidor. Las credenciales, la habilitación comercial y el recorrido físico siguen pendientes de verificación.

La cuenta, moneda, referencia e importe intervienen en la conciliación. El webhook consulta al proveedor antes de aplicar el cambio y el historial conserva eventos discrepantes para revisión administrativa. La captura de tarjeta ocurre en Mercado Pago. La configuración de vendedor, notificaciones, retornos y prueba con tarjeta está en la [guía de Orders](checkout-orders.md).

GET /pagos/metodos pertenece a pagos manuales. Su catálogo filtra EFECTIVO, SPEI, DEPOSITO y TARJETA. Usarlo para descubrir Mercado Pago excluiría Checkout Pro incluso con la bandera habilitada. La cotización móvil recibe el código MERCADO_PAGO y valida bandera, método activo, productos y sucursal. Una bandera apagada da 409 durante la cotización y 503 al iniciar la sesión de pago. RECOGIDA exige sucursal y pago electrónico. DOMICILIO exige un domicilio propio y cobertura de reparto. CONTRA_ENTREGA exige además que la sucursal lo permita. Una lista vacía del catálogo manual no determina por sí sola la elegibilidad de la cotización.

El OpenAPI público de Render consultado durante la auditoría declaró 3.4.0 y los campos pago_id, estado, estado_checkout, checkout_url y vence. El entorno sintético local, con carga de .env deshabilitada, resolvió MERCADO_PAGO_ENABLED en false. La configuración privada efectiva de Render y la respuesta recibida por el teléfono siguen sin verificar.

| Operación | Acceso | Uso |
|---|---|---|
| GET /pagos/metodos | Usuario autenticado | Catálogo de pagos manuales activos |
| POST /movil/cotizaciones | Cliente | Cotiza inventario, modalidad y método. Responde 201 |
| POST /movil/checkout | Cliente | Reserva usando cotizacion_id e Idempotency-Key. Responde 201 |
| GET /movil/pedidos y GET /movil/pedidos/{oid} | Cliente | Seguimiento de pedidos propios |
| POST /movil/pedidos/{oid}/checkout-pro | Cliente | Inicia o recupera el intento del pedido propio |
| GET /movil/pedidos/{oid}/checkout-pro | Cliente | Devuelve el intento propio y acepta pago_id para seleccionar uno concreto |
| POST /webhooks/mercado-pago | Proveedor con firma | Consulta y concilia la transacción autenticada |
| GET /administracion/pagos/mercado-pago/eventos | Administrador | Revisa discrepancias y eventos paginados |
| PUT /administracion/pagos/mercado-pago/resolucion | Administrador | Registra resolución y responsable de una revisión pendiente |
