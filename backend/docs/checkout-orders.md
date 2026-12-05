# Checkout Pro con Orders · V3.4

Mercado Pago México documenta el checkout alojado con Orders en modo manual. El servidor crea la order con un Access Token y un UUID de idempotencia, y entrega únicamente la URL de checkout a Flutter. El vendedor y la aplicación se verifican con los identificadores que devuelve Mercado Pago. La aplicación concreta del propietario queda pendiente de validación en el portal y de una compra de prueba. El aviso sobre Preferences no establece aquí una fecha de retirada.

La guía de creación menciona un Access Token de prueba y la referencia también describe credenciales asociadas al usuario vendedor de prueba. Usa la combinación que el portal habilite para esa aplicación y país. No mezcles credenciales de distintos vendedores. El comprador, la Public Key, su contraseña y su código de verificación no son secretos de servidor requeridos por este flujo. [Guía de creación](https://www.mercadopago.com.mx/developers/es/docs/checkout-pro-orders/create-order) · [Referencia de creación](https://www.mercadopago.com.mx/developers/es/reference/online-payments/checkout-pro/create-order/post)

## Qué cambia para pagos existentes y nuevos

| Aspecto | Preferences · V3.3 | Orders · V3.4 |
|---|---|---|
| Inicio | Preferencia y `init_point` | `POST /v1/orders`, Bearer del servidor, `processing_mode=manual`, `type=online`, importe decimal como cadena y `checkout_url` |
| Recuperación | Búsqueda de preferencia por referencia externa | Repetición del mismo cuerpo persistido con el mismo UUID en `X-Idempotency-Key` mientras la reserva siga vigente |
| Identidad | ID de preferencia y pago numérico | ID de order `ORD…` y transacción `PAY…`. El evento guarda la order y el pago conserva el identificador de la transacción |
| Webhook | Lectura de `/v1/payments/{id}` para intentos históricos | Lectura de `/v1/orders/{id}`; se verifican vendedor, aplicación, país, MXN, referencia, importe, estado de la order y de la transacción |
| Retorno | `back_urls` | `config.online.success_url`, `failure_url` y `pending_url`. Volver a la app actualiza la pantalla |
| Reserva | Venta pendiente del checkout móvil | Se reutiliza la venta. La vigencia de la order se calcula en segundos desde la reserva. Una aprobación tardía se registra para conciliación |

La revisión `d34000100001` agrega a `gestion_interna.intentos_mp` el ID externo de Orders, su UUID único y el cuerpo reproducible de creación. Amplía el campo de identificación de eventos. Las filas de V3.3 conservan sus datos y tienen los nuevos campos nulos. Las tablas siguen en el esquema privado. El rollback local comprueba que pueda conservarse el historial. En la base de desarrollo que ya tiene `d33000100001` solo corresponde evaluar la revisión incremental. [Consulta oficial de la order](https://www.mercadopago.com.mx/developers/es/reference/online-payments/checkout-pro/get-order/get)

## Preparar el ambiente de prueba

1. En **Tus integraciones**, seleccionar la aplicación de Checkout Pro para el vendedor de prueba mexicano. Comprobar que el portal admita el evento **Order (Mercado Pago)**. Configurar en el servidor el Access Token del ambiente habilitado, el User ID **del vendedor** y el Application ID de esa misma aplicación.
2. En **Configuración de Webhooks → Prueba**, registrar la URL HTTPS pública que termina en `/webhooks/mercado-pago`, seleccionar **Order (Mercado Pago)** y **Chargebacks**, y guardar. Copiar la firma secreta al gestor de secretos del servidor. Mantener el tópico de pagos históricos si quedan intentos de Preferences por conciliar. El endpoint acepta una firma HMAC-SHA256 sobre el ID con su capitalización original, el ID de solicitud y el timestamp. El cuerpo recibido no acredita el pago. [Configuración oficial de notificaciones](https://www.mercadopago.com.mx/developers/es/docs/checkout-pro-orders/notifications) · [Validador del SDK oficial](https://github.com/mercadopago/sdk-python/releases/tag/3.3.0)
3. Configurar las variables de la tabla. La integración permanece apagada por defecto. Habilitarla únicamente en el ambiente de pruebas elegido, después de configurar el webhook, las credenciales y los retornos. Para validar el recorrido completo, usar un comprador y una tarjeta de prueba y comparar el GET de la order, los eventos administrativos y el pedido local. [Compra con tarjeta de prueba](https://www.mercadopago.com.mx/developers/es/docs/checkout-pro-orders/integration-test/test-purchase-with-card)

| Variable de servidor | Valor esperado |
|---|---|
| `MERCADO_PAGO_ENABLED` | `false` por defecto |
| `MERCADO_PAGO_ACCESS_TOKEN` | Token privado del vendedor de pruebas |
| `MERCADO_PAGO_WEBHOOK_SECRET` | Firma secreta de esa aplicación y ambiente |
| `MERCADO_PAGO_COLLECTOR_ID` | ID numérico de la cuenta vendedora |
| `MERCADO_PAGO_APPLICATION_ID` | ID numérico de la aplicación |
| `MERCADO_PAGO_NOTIFICATION_URL` | URL HTTPS registrada manualmente en el portal |
| `MERCADO_PAGO_SUCCESS_URL`, `MERCADO_PAGO_FAILURE_URL`, `MERCADO_PAGO_PENDING_URL` | URLs HTTPS del comercio. Flutter puede asociarlas como App Links o Universal Links |

## Flutter y conciliación

Conservar la secuencia de cotización y reserva de V3.3. Con un cliente HTTP que ya envía el JWT del comprador, iniciar o recuperar el intento mediante el mismo contrato. El cliente guarda la clave de idempotencia antes del primer POST. El backend administra un UUID independiente para Mercado Pago.

```dart
final path = '/movil/pedidos/$pedidoId/checkout-pro';
final result = await dio.post(path, options: Options(headers: {'Idempotency-Key': claveGuardada}));
final url = result.data['checkout_url'] as String?;
if (url != null) await abrirEnNavegadorDelSistema(Uri.parse(url));
// Al regresar o reanudar la aplicación
final intento = (await dio.get(path)).data;
final pedido = (await dio.get('/movil/pedidos/$pedidoId')).data;
```

Se acredita una order con estado y detalle `processed/accredited` cuando su única transacción también está acreditada y sus importes coinciden con el total pagado y con el pedido persistido. Un estado `created`, `processing` o `action_required` conserva la reserva pendiente. Un fallo o cancelación permite reintentar si la reserva local continúa vigente. Las discrepancias y órdenes con múltiples transacciones requieren revisión. Para la integración inicial se eligió el cobro completo por una transacción. [Estados oficiales](https://www.mercadopago.com.mx/developers/es/docs/checkout-pro-orders/payment-management/status/order-status)

Reembolsos y contracargos se concilian con la order verificada, sus transacciones y el importe devuelto. Un importe discrepante, una aprobación tras vencimiento o una segunda identidad externa se revisan desde `GET /administracion/pagos/mercado-pago/eventos`. El administrador puede registrar la resolución en `PUT /administracion/pagos/mercado-pago/resolucion`. El flujo conserva el ticket y evita reponer automáticamente mercancía entregada. Una disputa abierta conserva el estado EN_DISPUTA. El detalle reimbursed se registra como CONTRACARGO_REINTEGRADO para cotejarlo con la liquidación del vendedor antes de ajustar el pago. La cancelación y el reembolso remotos continúan como operaciones explícitas del propietario. La API oficial dispone de `POST /v1/orders/{id}/cancel` y `POST /v1/orders/{id}/refund`. [Notificaciones de contracargos](https://www.mercadopago.com.mx/developers/es/docs/checkout-pro-orders/chargebacks/notifications) · [Cancelaciones y reembolsos](https://www.mercadopago.com.mx/developers/es/docs/checkout-pro-orders/refunds-cancellations)

## Pruebas locales

Desde `backend/`, usar Python 3.12 con las dependencias existentes y PostgreSQL desechable en loopback. Definir `APP_ENV=test`, `RUN_POSTGRES_INTEGRATION_TESTS=1` y `TEST_DATABASE_URL` con base `reposteria_audit_test` y un rol exclusivo de pruebas que pueda crear bases efímeras. Ejecutar `python -m pytest tests -q`. Para repetir solo las pruebas de pago y concurrencia, ejecutar `python -m pytest tests/commercial/test_checkout_pro.py tests/integration/test_commerce_concurrency.py -q`. Los transportes HTTP simulan creación, timeout y notificaciones. El ensayo externo del checkout requiere un ambiente HTTPS y las credenciales que el propietario configure allí.
