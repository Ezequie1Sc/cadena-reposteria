# Contrato para Gemini Neon

Consultar GET /movil/pagos/capacidades con el bearer de sesión antes de inicializar el SDK. La configuración efectiva actual devuelve pagos_nativos=false, tarjetas_guardadas=false, public_key=null, marcas=[] y autenticacion_adicional=NO_DISPONIBLE. checkout_pro refleja la configuración del flujo alojado. Conservar CheckoutResponse V3.5.1.

Perfil OpenAPI local verificado:

- Administración habilitada: 137 rutas y 178 operaciones HTTP.
- Administración deshabilitada: 129 rutas y 168 operaciones HTTP.
- La configuración del backend usa `ADMINISTRACION_HABILITADA`. El contrato definitivo incluye los módulos administrativos y conserva las 130 rutas y 170 operaciones de V3.5.1. Las capacidades nuevas no cambian las rutas históricas.

La arquitectura selecciona Checkout API Orders y Core Methods Android 1.0.4, Android API 23+, Kotlin 2+. Usar los campos seguros del SDK y la instancia MercadoPagoSDK.getInstance().coreMethods. Los controladores Flutter ordinarios de PAN y CVV identificados en la propuesta no deben capturar tarjetas reales. Para tarjeta nueva, generateCardToken recibe estados seguros del número, vencimiento, código de seguridad e identificación conforme a la firma del SDK. Para guardada, usar la sobrecarga con el cardId del proveedor (tarjeta_sdk) y el campo seguro requerido. Nunca reconstruir tokens ni reutilizar el de pago para inscripción. [Integración Android](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/payment-integration/mobile/cards).

La tarjeta animada puede mostrar marca, ultimos_cuatro, mes, anio, predeterminada y estado. Para el giro y animaciones puede reaccionar a foco, validez y marca comunicados por campos seguros. En el reverso mostrar un marcador fijo. Evitar telemetría del contenido, capturas y persistencia de tokens. Cada tarjeta usa id para la API local y tarjeta_sdk exclusivamente para el SDK.

Los métodos y esquemas están en DulceGestion-Backend-V3.6.0-OpenAPI.json. POST de pago y POST de inscripción llevan claves UUID distintas. El consentimiento de guardado debe estar desactivado por defecto. Un alta fallida después de una aprobación financiera solo actualiza el resultado de guardado. La pantalla de confirmación se deriva del estado del pago y del pedido.

Un 401 requiere recuperar sesión, un 403 indica acceso denegado, un 404 recurso inaccesible, un 409 conflicto o conciliación, un 422 solicitud inválida, un 429 requiere respetar Retry-After y un 503 puede indicar indisponibilidad o incertidumbre. Ante timeout conservar la clave y consultar. Un challenge Android permanece bloqueado, sin endpoint de continuación. El retorno de la app no demuestra aprobación.

## Recuperación cuando Flutter desconoce `pid`

Desde Backend V3.6.1 use primero el GET de recuperación con la clave original. El procedimiento de repetición del POST que sigue corresponde a V3.6.0. [Handoff de Flutter V3.2.2](FLUTTER_V3.2.2_HANDOFF.md)

Antes de enviar el POST, Flutter debe conservar la misma cabecera UUID `Idempotency-Key`. Si la respuesta HTTP de creación se pierde y Flutter no recibió `pago_id` ni `pid`, repita `POST /movil/pedidos/{oid}/pagos-nativos` con la misma clave, pedido, cuenta y datos compatibles. El backend encuentra el registro previo y no envía una segunda creación a Mercado Pago.

No reutilice una clave con otro pedido, usuario, método o importe. Si la solicitud inicial quedó incierta, conserve la clave y consulte el resultado mediante la operación repetida. El identificador `pid` solo se necesita para `GET /movil/pedidos/{oid}/pagos-nativos/{pid}` después de haberlo recibido o recuperado en una respuesta posterior.

## Llamadas del cliente

| Método y ruta | Cuerpo y resultado |
|---|---|
| GET /movil/pagos/capacidades | Sin cuerpo. Leer PaymentCapabilities al entrar al checkout. |
| POST /movil/pedidos/{oid}/pagos-nativos | CardPayment y cabecera Idempotency-Key UUID. Devuelve NativePayment. |
| GET /movil/pedidos/{oid}/pagos-nativos/{pid} | Devuelve el intento nativo de ese pedido y usuario. |
| GET /movil/cartera/tarjetas | Lista de SavedCard. Una lista vacía representa una cartera sin tarjetas confirmadas visibles. |
| POST /movil/cartera/tarjetas | CardEnrollment y cabecera Idempotency-Key UUID exclusiva del alta. Devuelve SavedCard. |
| PUT /movil/cartera/tarjetas/{card_id}/predeterminada | Sin cuerpo. Devuelve la selección vigente. |
| DELETE /movil/cartera/tarjetas/{card_id} | Sin cuerpo. Un 204 confirma la baja. |

Ejemplo sintético de inscripción con consentimiento independiente

```json
{"token":"syntheticSeparateToken","consentimiento":true}
```

Ejemplo sintético de una tarjeta confirmada

```json
{"id":"10000000-0000-4000-8000-000000000001","tarjeta_sdk":"syntheticCard","marca":"visa","ultimos_cuatro":"1234","mes":12,"anio":2090,"predeterminada":false,"estado":"ACTIVA"}
```

Ejemplo sintético de pago con esa tarjeta después de generar un token nuevo

```json
{"token":"syntheticFreshPaymentToken","marca":"visa","tipo":"credit_card","tarjeta_id":"10000000-0000-4000-8000-000000000001"}
```

Un resultado financiero puede llevar CONSULTAR, FINALIZAR o REVISION. Con REVISION mostrar conciliación pendiente y conservar el identificador. Con FINALIZAR detener el sondeo y mostrar el resultado comercial. puede_reintentar permite presentar un nuevo intento tras un resultado terminal compatible y requiere token y clave nuevos. registro_tarjeta indica OPERACION_INDEPENDIENTE. Solo la respuesta confirmada del alta permite reflejar una tarjeta como guardada.

Para Android usar el BoM com.mercadopago.android.sdk:sdk-android-bom:1.0.4 y el módulo core-methods verificado para el proyecto. La homologación deberá compilar el módulo Android real y confirmar la firma de cada sobrecarga contra esa versión antes de activar la interfaz de captura. La Public Key se entrega únicamente cuando exista una capacidad efectiva. Los UUID locales y las referencias de tarjeta no son credenciales de autorización.

El POM publicado por Mercado Libre confirma core-methods 1.0.4 para el BoM 1.0.4. Configurar el repositorio oficial android-releases al integrar Android. El proyecto oficial indica Jetpack Compose BoM 2024.12.01 o posterior. [POM del proveedor](https://artifacts.mercadolibre.com/repository/android-releases/com/mercadopago/android/sdk/sdk-android-bom/1.0.4/sdk-android-bom-1.0.4.pom) · [Instalación del SDK](https://github.com/mercadopago/sdk-android).

| Sobrecarga de generateCardToken | Argumentos documentados |
|---|---|
| Tarjeta nueva | cardNumberState, expirationDateState y securityCodeState de tipo PCIFieldState, más buyerIdentification de tipo BuyerIdentification. |
| Tarjeta registrada | cardId de tipo String, securityCodeState y buyerIdentification obligatorios. expirationDateState es opcional. |

La identificación y los estados PCI permanecen en la integración nativa. Para el backend se toma el token del resultado exitoso. Evitar imprimir el objeto de éxito o de error. La marca visible puede derivarse de la resolución de medios de pago del SDK. Mantener el BIN dentro del flujo nativo y enviar a DulceGestión solo la marca resuelta. [Métodos de tokenización en Android](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/payment-integration/mobile/cards).
