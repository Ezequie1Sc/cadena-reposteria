# Recuperación · esquema 1

El almacén cifrado contiene una lista por ambiente, origen y usuario. Cada registro identifica tipo, UUID v4, fecha UTC, estado y, para pagos, pedido y eventual pago. El ID interno de tarjeta seleccionado pertenece a purchase.v4, separado del journal financiero. Las referencias v3 se migran conservando los identificadores. Las referencias comerciales antiguas de Mercado Pago sin modalidad representan el flujo alojado histórico.

## Invariantes

- Una cola compartida serializa lectura, modificación y escritura. La sección de exclusión por cuenta y pedido o alta cubre captura, registro, POST y consulta. Una segunda operación simultánea no espera para cobrar.
- Ausencia de la clave equivale a lista inicial. JSON vacío, elementos inválidos, versión futura, claves duplicadas, datos incompatibles o fallo de lectura bloquean la escritura. La cuarentena conserva el valor original en su ubicación.
- Antes de transmitir se espera la escritura y su lectura idéntica. El reintento autorizado sustituye el registro anterior en una única escritura. Un fallo entre escritura y POST puede dejar un registro sin intento remoto. Un 404 posterior no permite descartarlo.
- Al restaurar una sesión QA se consultan referencias abiertas. La recuperación de pago sin total local no acredita ni elimina el registro. Abrir la compra desde Mis pedidos permite contrastar el importe. Las consultas manuales conservan la clave. CONSULTAR admite hasta tres consultas por ejecución con pausas de dos y cuatro segundos. REVISION, 3DS pendiente o discrepancia conservan el bloqueo.
- El pago requiere APROBADO, intento APROBADO, CONFIRMADO, APLICADA, FINALIZAR, incertidumbre falsa, pago positivo coherente, MXN e importe coincidente. Se limpia solo el carrito coincidente. Un rechazo o cancelación permite otro intento únicamente con FINALIZAR, pedido PENDIENTE, reserva ACTIVA, autorización explícita del servidor, confirmación del cliente, nuevo token y UUID.
- El alta recuperada requiere FINALIZAR y CONFIRMADA con tarjeta válida o ELIMINADA sin tarjeta. Los estados inciertos conservan la entrada. Una respuesta directa válida de alta permite cerrar antes de refrescar la cartera.

## Incidentes

Ante 401 volver a autenticar al mismo titular. Ante 403 comprobar rol y habilitación QA. Ante 404, 409, 422, 429, 503, timeout, desconexión o respuesta inválida conservar el UUID, esperar la ventana indicada por el servicio y consultar sin repetir el POST. Si persiste, escalar al responsable de conciliación con ambiente, hora e ID interno por canal autorizado. Nunca copiar el almacenamiento completo, tokens o datos de tarjeta al reporte. No existe una ruta contractual de desbloqueo local para un alta incierta.
