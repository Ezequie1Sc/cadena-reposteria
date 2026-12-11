# Contrato móvil V3.6.0

Usar el OpenAPI exportado del backend y FLUTTER_V3.2.0_NATIVE_PAYMENT_HANDOFF.md. Los endpoints autenticados se encuentran bajo /movil/. Los cambios son aditivos. La consulta de un intento nativo verifica usuario, pedido, pago y producto. Las guías NATIVE_CARD_PAYMENT_GUIDE.md y SAVED_CARDS_API_GUIDE.md detallan cuerpos y estados. Checkout Pro conserva su respuesta anterior.

La nueva ruta de webhook está reservada al proveedor. Flutter nunca necesita la clave privada ni la firma HMAC. El servidor deshabilita escritura financiera real incluso si se solicitan las capacidades mediante variables de entorno.
