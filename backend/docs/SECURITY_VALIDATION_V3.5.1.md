# Validación de seguridad del candidato

El GET móvil cruza intento, pago, venta y pedido y restringe por el cliente autenticado; pago_id añade un filtro. La creación verifica actores y subtotal de detalles frente al total reservado. La recuperación de Orders por ID exige concordancia de ID, referencia, moneda, país, vendedor, aplicación e importe antes de asociar la respuesta. Las preferencias históricas conservan su flujo de verificación.

Las solicitudes salientes usan el cliente con base fija de Mercado Pago. Los logs nuevos omiten la ruta, el payload y las cabeceras. El validador rechaza autoridades distintas de las permitidas, puertos explícitos, dominios falsificados, credenciales, controles y espacios. La emisión de webhook requiere firma y lectura posterior del recurso. El retorno del navegador no interviene en la acreditación.

La conciliación operativa exige acceso al entorno del backend. La ruta HTTP de vencimiento exige administrador. La recuperación de Orders sin ID valida la unicidad del resultado, formato del ID, referencia, vendedor, aplicación, moneda y total. El vencimiento verifica la identidad antes de solicitar al proveedor una cancelación. Para el historial de Preferences se cotejan ID, vendedor, referencia, moneda e importe del pago consultado. La consulta móvil GET sigue siendo local.

Las pruebas utilizan datos sintéticos. La inspección de secretos cubre los cambios del backend y excluye .env y credenciales privadas. La aceptación de credenciales, la firma real y el recorrido físico quedan para el ensayo externo autorizado. [Diagnóstico inicial](CHECKOUT_ROOT_CAUSE_ANALYSIS.md)
