# Validación de seguridad financiera

El GET del pago exige sesión de cliente, UUID de la operación, pedido propio e identidad financiera coincidente. La clave de idempotencia identifica la solicitud dentro de la cuenta. La autorización procede de la sesión y de la relación cliente–pedido. Un intento histórico sin contexto acreditable se deriva a revisión.

El GET del alta consulta la cartera del cliente, en el vendedor y ambiente de la aplicación. La clave foránea compuesta impide enlazar una tarjeta de otra cartera. Los GET leen el diario local y funcionan al suspender la creación. Los POST mantienen el control de capacidad y los límites de cuerpo JSON de 4096 bytes. TokenInput conserva SecretStr y el cliente del proveedor registra producto, método, código y duración.

Para el webhook se conserva el identificador alfanumérico en el manifiesto HMAC, se comprueban tiempo, firma y secreto propio, y se obtiene la Order mediante una consulta autenticada. La acreditación exige referencia, comercio, aplicación, moneda e importe y aplica la transición bajo bloqueo del pedido. La identidad local persistida añade una comprobación frente a cambios de configuración. [Notificaciones oficiales](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/notifications) · [Corrección del manifiesto en el SDK oficial](https://github.com/mercadopago/sdk-python/releases)

La guía oficial de tarjetas muestra customer_id, user_id y live_mode en los ejemplos de respuesta. La prueba externa debe comprobarlos con las credenciales y el SDK del comercio, y verificar que el token fresco pertenece al flujo de tarjeta seleccionado. En una respuesta sin identidad suficiente, el alta queda pendiente de revisión. [Guardar tarjetas](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/payment-management/improve-payment-approval/saved-cards)

La revisión local incluyó pip check, pip-audit sobre requirements-dev.txt y su inclusión de requirements.txt, y búsqueda de patrones de claves privadas, JWT y tokens de proveedores en código, pruebas, documentación y plantillas. El archivo .env privado quedó excluido. La auditoría de dependencias informó cero avisos conocidos. La inspección de logs de Render, configuración de proxies y cumplimiento PCI DSS requiere evidencia operativa independiente.

El PostgreSQL 18.6 final se ejecutó solo en loopback, puerto 56451, con una base desechable
de nombre `reposteria_audit_test`. La ejecución aprobó 1,883 pruebas y cero omisiones.
No se realizó homologación de Mercado Pago ni afirmación de cumplimiento PCI DSS.
