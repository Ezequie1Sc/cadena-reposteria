# Recuperar un alta de tarjeta

GET /movil/cartera/tarjetas/recuperacion recibe bearer e Idempotency-Key UUID del alta consentida. La cartera se resuelve por cliente autenticado, vendedor y ambiente. La consulta une el alta con la tarjeta por cartera e identificador local y puede ejecutarse con el registro de nuevas tarjetas apagado.

CONFIRMADA devuelve la tarjeta visible. ELIMINADA finaliza el seguimiento de un alta que ya produjo una tarjeta dada de baja. INCIERTA requiere revisión, con tarjeta nula. Una cartera todavía en creación puede responder 409. Si se perdió la respuesta externa antes de persistir una referencia inequívoca, conserve la operación abierta. El GET consulta únicamente datos locales. La coincidencia de cuatro dígitos, marca y vencimiento resulta insuficiente para asociar una tarjeta.

La integración de Orders utiliza payer.customer_id y un token nuevo para el pago. La tarjeta local y tarjeta_sdk tienen propósitos distintos. [Guía oficial de Customers/Cards y Orders](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/resources/migrate-payments-to-orders)
