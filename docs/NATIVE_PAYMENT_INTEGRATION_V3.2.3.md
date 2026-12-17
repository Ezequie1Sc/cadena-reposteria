# Contratos móviles · FastAPI 3.6.2

La tabla se obtuvo de docs/openapi.json local y se contrastó con app/modules/mobile/routes.py, schemas.py y operations.py, además de payments/native_routes.py, checkout_routes.py y checkout.py. Las dos recuperaciones adicionales aparecen en el router Python y faltan en el JSON. Verificar despliegue antes de operar.

Todas las rutas usan Bearer de cliente. El detalle de pedido acepta CurrentUser y comprueba la propiedad para CLIENTE o permisos de sucursal para personal. Las demás requieren ClientUser. Idempotency-Key es UUID. Los ID de pedido y pago son enteros positivos. El signo ? identifica valores opcionales según OpenAPI.

Método y ruta | Parámetros | Cuerpo | Respuesta | HTTP documentado
---|---|---|---|---
POST /movil/pedidos/{oid}/checkout-pro | path oid, header Idempotency-Key | CheckoutRequest | CheckoutResponse | 200, 401, 403, 404, 409, 422, 429, 503
GET /movil/pedidos/{oid}/checkout-pro | path oid, query pago_id? | — | CheckoutResponse | 200, 401, 403, 404, 409, 422, 429, 503
GET /movil/pedidos/{oid}/pagos-nativos/{pid} | path oid, path pid | — | NativePayment | 200, 401, 403, 404, 409, 422, 429, 503
POST /movil/pedidos/{oid}/pagos-nativos | path oid, header Idempotency-Key | CardPayment | NativePayment | 200, 401, 403, 404, 409, 413, 415, 422, 429, 503
POST /movil/cartera/tarjetas | header Idempotency-Key | CardEnrollment | SavedCard | 200, 401, 403, 404, 409, 413, 415, 422, 429, 503
GET /movil/cartera/tarjetas | — | — | Lista de SavedCard | 200, 401, 403, 404, 409, 422, 429, 503
DELETE /movil/cartera/tarjetas/{card_id} | path card_id | — | — | 204, 401, 403, 404, 409, 422, 429, 503
PUT /movil/cartera/tarjetas/{card_id}/predeterminada | path card_id | — | SavedCard | 200, 401, 403, 404, 409, 422, 429, 503
GET /movil/pagos/capacidades | — | — | PaymentCapabilities | 200, 401, 403, 404, 409, 422, 429, 503
POST /movil/cotizaciones | — | QuoteRequest | Quotation | 201, 422
POST /movil/checkout | header Idempotency-Key | Confirm | OrderId | 201, 422
GET /movil/pedidos | query activos?, query limit?, query offset? | — | Lista de Tracking | 200, 422
GET /movil/pedidos/{oid} | path oid | — | Tracking | 200, 422
GET /movil/pedidos/{oid}/pagos-nativos/recuperacion | path oid, header Idempotency-Key original | — | RecoveredPayment | 200, 401, 403, 404, 409, 422, 429, 503
GET /movil/cartera/tarjetas/recuperacion | header Idempotency-Key original | — | EnrollmentRecovery | 200, 401, 403, 404, 409, 422, 429, 503

## Campos

- **CheckoutRequest** — objeto vacío
- **CheckoutResponse** — pago_id, estado, estado_checkout, estado_pedido, estado_reserva, checkout_url, vence, accion
- **NativePayment** — pago_id, estado, estado_pedido, estado_reserva, accion, moneda, importe, puede_reintentar, registro_tarjeta?
- **CardPayment** — token, marca, tipo, tarjeta_id?
- **CardEnrollment** — token, consentimiento
- **SavedCard** — id, tarjeta_sdk, marca, ultimos_cuatro, mes, anio, predeterminada, estado
- **PaymentCapabilities** — checkout_pro, pagos_nativos, tarjetas_guardadas, marcas, autenticacion_adicional, public_key
- **QuoteRequest** — productos, modalidad, sucursal_id?, domicilio_id?, metodo?
- **Quotation** — productos, sucursal_id, modalidad, metodo, subtotal, descuento, envio, total, distancia_km, domicilio, origen, tarifa_aplicada, cotizacion_id, vence
- **Confirm** — cotizacion_id
- **OrderId** — pedido_id
- **Tracking** — productos, sucursal_id, modalidad, metodo, subtotal, descuento, envio, total, distancia_km, domicilio, origen, tarifa_aplicada, pedido_id, folio, estado, estado_pago, ticket_id, historial, cambio
- **RecoveredPayment** — NativePayment más estado_intento y operacion_incierta.
- **EnrollmentRecovery** — accion, estado y tarjeta nullable.

La cotización usa sucursal para RECOGIDA o domicilio para DOMICILIO. Contra entrega solo a domicilio. Las consultas de pedidos admiten activos, limit y offset, con 20 y 0 como valores iniciales de paginación. El checkout conserva su clave si se pierde la respuesta. Checkout Pro admite un cuerpo vacío y GET con pago_id opcional.

El token ASCII alfanumérico de 16 a 256 caracteres no puede ser exclusivamente numérico. El consentimiento del alta debe ser verdadero. El ID externo tarjeta_sdk solo identifica la captura de CVV. El POST usa tarjeta_id interno y omite ese campo para tarjeta nueva. El backend comprueba la propiedad y vigencia. Solo se acepta ACTIVA. ELIMINACION_INCIERTA bloquea el uso. El servidor limita pagos y altas a 12 intentos por minuto por usuario para cada operación. Consultar [reglas de recuperación](FINANCIAL_RECOVERY_JOURNAL_V3.2.3.md).

## Evidencia Android

Se inspeccionó classes.jar del AAR core-methods 1.0.4 en caché mediante javap. CardToken expone firstSixDigits, liveMode y token. CoreMethods.getPaymentMethods recibe String y devuelve una lista de PaymentMethod con id y paymentTypeId. Android utiliza los metadatos del token sin leer el número desde PCI Fields. Solo acepta una coincidencia inequívoca visa o master con credit_card o debit_card. Se bloquean resultados múltiples, BIN ausente, tipo desconocido y token identificado como live. Si el token de CVV carece de metadatos se detiene el pago.

La clave pública se obtiene del backend. El SDK rechaza cambiar de clave dentro del mismo proceso. Las capacidades se revalidan después de la captura. Verificar en dispositivo ambas marcas y ambas modalidades. El selector abre un alta independiente con consentimiento. Pagar con tarjeta nueva no la registra.
