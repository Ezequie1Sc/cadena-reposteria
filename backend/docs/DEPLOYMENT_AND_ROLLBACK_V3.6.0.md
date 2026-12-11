# Despliegue y rollback pendientes de autorización

1. Crear un entorno aislado con base desechable. En Mercado Pago Developers seleccionar la aplicación de prueba mexicana, revisar el producto Checkout API y las credenciales de prueba del mismo vendedor. Verificar que el vendedor permita Customers y Cards.
2. Cargar en el gestor privado del servidor MERCADO_PAGO_ACCESS_TOKEN, MERCADO_PAGO_WEBHOOK_SECRET, MERCADO_PAGO_COLLECTOR_ID y MERCADO_PAGO_APPLICATION_ID. MERCADO_PAGO_PUBLIC_KEY corresponde al mismo ambiente. Mantener separadas las credenciales de pruebas y producción. Asignar el secreto de firma del destino Checkout API a MERCADO_PAGO_NATIVE_WEBHOOK_SECRET. El destino histórico usa MERCADO_PAGO_WEBHOOK_SECRET. Contrastar ambos destinos en el panel del comercio.
3. Registrar en prueba la URL HTTPS del backend seguida de /webhooks/mercado-pago/checkout-api para eventos de Orders. Conservar el webhook alojado de Checkout Pro. Validar firma, repetición, recursos fuera de orden y consultas posteriores a Orders. [Notificaciones](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/notifications).
4. Aplicar d36000100001 primero en la base aislada, comprobar privilegios y verificar GET /health y GET /movil/pagos/capacidades. Mantener MERCADO_PAGO_NATIVE_PAYMENTS_ENABLED=false y MERCADO_PAGO_SAVED_CARDS_ENABLED=false. MERCADO_PAGO_ENABLED controla Checkout Pro.
5. Antes de cualquier activación futura, validar con el SDK la compra con tarjeta de prueba, pago y alta independientes, challenge y cancelación, webhook, disputa de identidad, ticket único y recuperación tras timeout. Autorizar por separado pruebas externas y despliegue.

Para rollback operativo suspender nuevas operaciones y mantener disponibles las consultas y la conciliación de pendientes. No volver a un binario que desconozca los intentos nativos mientras existan. Si se comprueba que la migración está vacía, respaldar y probar alembic downgrade d35000100001 en aislamiento antes de solicitar la ejecución en destino.

## Aceptación externa pendiente

| Paso en sandbox autorizado | Evidencia que debe conservar el responsable |
|---|---|
| Preparar aplicación, vendedor y comprador de prueba en México. Configurar una URL HTTPS aislada y el rol de base de datos del servicio. | Ambiente, identificador público de la aplicación y fecha. Verificar que el rol del servicio opera en gestion_interna y que los roles públicos carecen de acceso. |
| Crear un pedido independiente con precio y reserva conocidos. Generar el token con campos seguros Android usando una tarjeta de prueba oficial. | Identificadores locales, importe MXN y estado inicial. |
| Autorizar un solo pago. Simular pérdida de la respuesta del backend tras la creación. Reiniciar la aplicación y consultar con el mismo identificador o la misma clave. | Una sola order, una venta, un ticket y el descuento de existencias previsto. Excluir el token y la URL de autenticación de las capturas. |
| Tras consentimiento separado, generar otro token de alta. Registrar, listar, elegir predeterminada y realizar una compra independiente con un token nuevo para la tarjeta guardada. | La tarjeta pertenece al mismo comprador, el contador de cargos del primer pedido permanece en uno y cada pedido conserva su ticket. |
| Provocar challenge, abandono y expiración mediante escenarios oficiales del proveedor después de verificar la presentación Android. Reenviar la notificación firmada. | Estado bancario verificado mediante GET de Orders, procesamiento único del webhook y concordancia de reserva e inventario. |
| Provocar pérdida de respuesta de alta o baja. Ejecutar la conciliación correspondiente. | Un resultado incierto se muestra como pendiente. La operación de guardado o eliminación nunca invoca la creación de un cobro. |

En Render, preparar las variables en el entorno aislado y usar la misma configuración de arranque de FastAPI que el backend existente. Para Supabase, revisar en la configuración de Data API la lista de esquemas expuestos y las concesiones reales al usuario de aplicación. La revisión local ejercitó PostgreSQL. Los valores y permisos de la infraestructura desplegada requieren comprobación independiente.
