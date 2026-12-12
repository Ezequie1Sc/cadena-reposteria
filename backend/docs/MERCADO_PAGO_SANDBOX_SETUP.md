# Prueba financiera aislada en México

1. Prepare un backend y base vacía dedicados al vendedor de prueba. No copie clientes, tarjetas, pedidos ni eventos de producción.
2. Obtenga Public Key y Access Token desde **Tus integraciones → aplicación → Credenciales → Prueba**. La API usa `https://api.mercadopago.com`. En Android el SDK selecciona el entorno con la Public Key.
3. Configure el servicio según [la guía de variables](MERCADO_PAGO_RENDER_ENVIRONMENT.md). Active una sola capacidad para verificar sus dependencias y después pruebe ambas.
4. Use las tarjetas y nombres de titular de la tabla oficial de **Orders** para la prueba controlada. Compruebe procesamiento y rechazo antes del escenario aprobado. Capture únicamente identificadores internos, estados y hora.
5. En Android use los campos seguros de Core Methods. Genere un token para el pago y otro para la inscripción consentida. Valide con la cuenta de prueba que la respuesta de Customers/Cards permite confirmar cliente, vendedor y ambiente.
6. Simule pérdida de respuesta cerrando el cliente después del envío y recupere mediante GET. Compruebe un solo intento y una sola venta. Simule una notificación repetida con el panel de pruebas.

El flujo de Orders documenta 3DS. Falta demostrar la presentación y terminación del challenge en el puente Android Core Methods 1.0.4 de esta aplicación. Homologar con SDK y dispositivo fijados, retorno y cierre de la app, consulta autenticada y webhook firmado antes de cambiar el contrato. [Tarjetas de prueba](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/integration-test/cards) · [Core Methods](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/payment-integration/mobile/cards) · [3DS en Orders](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/payment-management/integrate-3ds)
