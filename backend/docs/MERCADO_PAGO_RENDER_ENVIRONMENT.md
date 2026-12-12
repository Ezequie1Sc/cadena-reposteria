# Configuración de Render para homologación

Utilice un servicio de staging y una base PostgreSQL dedicada. Compruebe en Tus integraciones que la aplicación corresponde al vendedor de México, seleccione **Prueba** y obtenga ambas credenciales de esa misma vista. La procedencia debe verificarse en el panel. El backend carece de una atestación que detecte credenciales de producción mal etiquetadas. [Prueba oficial con tarjetas](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/integration-test/cards)

| Variable | Valor o procedencia |
|---|---|
| APP_ENV | `staging` en homologación, `production` en producción |
| MERCADO_PAGO_ENVIRONMENT | `test` en homologación, `production` en producción |
| MERCADO_PAGO_HOMOLOGACION | `true` solo durante la prueba aislada, por defecto `false` |
| MERCADO_PAGO_NATIVE_PAYMENTS_ENABLED | `true` para ensayar Orders, por defecto `false` |
| MERCADO_PAGO_SAVED_CARDS_ENABLED | `true` para ensayar inscripciones, por defecto `false` |
| MERCADO_PAGO_PUBLIC_KEY | Public Key de prueba de la aplicación. Flutter la recibe al existir al menos una capacidad |
| MERCADO_PAGO_ACCESS_TOKEN | Access Token de prueba de la misma aplicación, exclusivamente en el servidor |
| MERCADO_PAGO_COLLECTOR_ID | Identificador numérico del vendedor dueño de la cuenta |
| MERCADO_PAGO_APPLICATION_ID | Identificador numérico de la aplicación seleccionada |
| MERCADO_PAGO_NATIVE_WEBHOOK_SECRET | Firma secreta entregada al configurar Webhooks en Prueba. Debe ser independiente de la firma de Checkout Pro |
| MERCADO_PAGO_ENABLED | Control de Checkout Pro, independiente de los dos permisos nativos |
| MERCADO_PAGO_WEBHOOK_SECRET | Firma de Checkout Pro cuando ese flujo está habilitado |

Con autorización de despliegue, cargue las variables en Environment del servicio aislado, guarde y reinicie. Configure el tópico de Orders en la URL HTTPS de staging terminada en `/webhooks/mercado-pago/checkout-api`. Si el panel entrega una sola firma compartida, mantenga Checkout Pro apagado en la integración dedicada. Cuando Checkout Pro esté activo requiere también MERCADO_PAGO_NOTIFICATION_URL, MERCADO_PAGO_SUCCESS_URL, MERCADO_PAGO_FAILURE_URL y MERCADO_PAGO_PENDING_URL, todas HTTPS. Consulte capacidades con una sesión de cliente antes de inicializar el SDK. [Notificaciones de Orders](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/notifications)

## Tabla técnica exacta

| Variable exacta | Tipo | Predeterminado | V3.6.0 | Nueva V3.6.1 | Prueba recomendada | Producción recomendada | Dependencias |
|---|---|---|---|---|---|---|---|
| `APP_ENV` | enum | `development` | Sí | No | `staging` o `test` | `production` | Debe corresponder a `MERCADO_PAGO_ENVIRONMENT` |
| `MERCADO_PAGO_ENABLED` | bool | `false` | Sí | No | Según ensayo de Checkout Pro | `false` hasta homologación | Credenciales Checkout Pro y URLs HTTPS |
| `MERCADO_PAGO_HOMOLOGACION` | bool | `false` | No | Sí | `true` solo en staging/test aislado | `false` | Ambiente de prueba y credenciales completas |
| `MERCADO_PAGO_ENVIRONMENT` | enum | No definido | No | Sí | `test` | `production` | Debe corresponder a `APP_ENV` |
| `MERCADO_PAGO_NATIVE_PAYMENTS_ENABLED` | bool | `false` | Sí | No | `true` solo tras configurar credenciales de prueba | `false` hasta homologación | Public Key, Access Token, Collector, Application y secreto nativo |
| `MERCADO_PAGO_SAVED_CARDS_ENABLED` | bool | `false` | Sí | No | `true` solo tras configurar credenciales de prueba | `false` hasta homologación | Public Key, Access Token, Collector y Application |
| `MERCADO_PAGO_PUBLIC_KEY` | texto público | vacío | Sí | No | Public Key de prueba | Public Key de producción solo tras aprobación | No concede operaciones sin las demás condiciones |
| `MERCADO_PAGO_ACCESS_TOKEN` | secreto servidor | vacío | Sí | No | Access Token de prueba | Access Token de producción solo tras aprobación | Nunca enviar al móvil |
| `MERCADO_PAGO_COLLECTOR_ID` | entero positivo | vacío | Sí | No | Vendedor de prueba | Vendedor autorizado | Debe coincidir con cuenta y aplicación |
| `MERCADO_PAGO_APPLICATION_ID` | entero positivo | vacío | Sí | No | Aplicación de prueba | Aplicación autorizada | Debe coincidir con Collector y credenciales |
| `MERCADO_PAGO_WEBHOOK_SECRET` | secreto servidor | vacío | Sí | No | Secreto Checkout Pro | Secreto Checkout Pro | Requerido solo por Checkout Pro |
| `MERCADO_PAGO_NATIVE_WEBHOOK_SECRET` | secreto servidor | vacío | Sí | No | Secreto independiente de Orders | Secreto independiente de producción | Debe diferir de Checkout Pro |
| `MERCADO_PAGO_NOTIFICATION_URL` | URL HTTPS | vacío | Sí | No | Opcional según ensayo Checkout Pro | URL HTTPS autorizada | Checkout Pro |
| `MERCADO_PAGO_SUCCESS_URL` | URL HTTPS | vacío | Sí | No | Opcional según ensayo Checkout Pro | URL HTTPS autorizada | Checkout Pro |
| `MERCADO_PAGO_FAILURE_URL` | URL HTTPS | vacío | Sí | No | Opcional según ensayo Checkout Pro | URL HTTPS autorizada | Checkout Pro |
| `MERCADO_PAGO_PENDING_URL` | URL HTTPS | vacío | Sí | No | Opcional según ensayo Checkout Pro | URL HTTPS autorizada | Checkout Pro |

Una configuración incompleta deshabilita automáticamente las capacidades. Cambiar banderas no modifica las constantes locales de revisión externa. La producción requiere credenciales reales aprobadas y permanece protegida por `homologacion_aislada=false`.

## Comparación directa con 54a692d

La base V3.6.0 ya definía las cuatro variables siguientes en `app/core/config.py`:

- `MERCADO_PAGO_NATIVE_PAYMENTS_ENABLED`
- `MERCADO_PAGO_SAVED_CARDS_ENABLED`
- `MERCADO_PAGO_PUBLIC_KEY`
- `MERCADO_PAGO_NATIVE_WEBHOOK_SECRET`

También ya existían `MERCADO_PAGO_ENABLED`, `MERCADO_PAGO_ACCESS_TOKEN`,
`MERCADO_PAGO_WEBHOOK_SECRET`, `MERCADO_PAGO_COLLECTOR_ID` y
`MERCADO_PAGO_APPLICATION_ID`. Las nuevas variables funcionales de V3.6.1 son
`MERCADO_PAGO_ENVIRONMENT` y `MERCADO_PAGO_HOMOLOGACION`, junto con la lógica
`homologacion_aislada` y el contexto financiero persistido.

El `.env.example` de V3.6.0 no exponía las cuatro variables nativas, aunque
el código sí las esperaba. V3.6.1 las incorpora explícitamente a la plantilla
para no convertir una omisión documental en una configuración accidental.
