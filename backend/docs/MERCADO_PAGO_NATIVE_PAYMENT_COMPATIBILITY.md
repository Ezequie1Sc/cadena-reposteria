# Compatibilidad del proveedor

| Concepto propuesto | Uso en la integración |
|---|---|
| card_token y security_code_token | El backend recibe token. Orders recibe transactions.payments[].payment_method.token. |
| installments | Entero dentro de payment_method. La implementación solicita un pago. |
| three_d_secure_mode y capture | Se omiten del contrato Orders. |
| card_id | UUID interno en tarjeta_id. tarjeta_sdk es la referencia para el SDK del cliente propietario. |
| customer_id | Se obtiene de la asociación privada en el servidor y se coloca en payer.customer_id para tarjeta guardada. |
| three_ds_url | La respuesta oficial de Orders puede incluir transactions.payments[].payment_method.transaction_security.url. La aplicación móvil todavía no presenta este enlace. |

Android Core Methods permite tokenizar con campos seguros. Card Payment Brick tiene otro contrato con orderId y clientToken. La capacidad efectiva de la aplicación del comercio y la presentación Android de 3DS siguen pendientes de prueba autorizada.

Fuentes oficiales consultadas el 10 de diciembre de 2026: [Tarjetas móviles](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/payment-integration/mobile/cards), [Tarjetas guardadas](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/payment-management/improve-payment-approval/saved-cards), [3DS](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/payment-management/integrate-3ds).
