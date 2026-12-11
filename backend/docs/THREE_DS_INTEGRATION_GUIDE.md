# Autenticación adicional

La creación automática solicita validation=on_fraud_risk y liability_shift=required en config.online.transaction_security. El proveedor puede emitir action_required con pending_challenge. La guía de Orders describe un iframe web. La URL puede llevar guest_token y debe tratarse como un secreto efímero. El backend descarta esta URL al interpretar la instantánea.

La documentación revisada no acredita un presentador Android compatible con Core Methods 1.0.4 para este challenge. La capacidad permanece deshabilitada incluso al solicitar su activación mediante variables de entorno. Para levantar el bloqueo se requiere confirmar con Mercado Pago el presentador soportado, verificar retorno, abandono y expiración en Android y contrastar cada resultado con la consulta autenticada de la order. Un callback de Flutter nunca confirma el cobro. [Guía oficial](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/payment-management/integrate-3ds).
