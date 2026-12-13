# Contrato Flutter V3.2.5 · Backend V3.6.5

## Activación y continuidad

Autenticar cada petición con la sesión del cliente. Consultar GET /movil/pagos/capacidades antes de ofrecer el flujo. En esta versión autenticacion_adicional permanece en NO_DISPONIBLE, incluso con homologación QA. El valor reservado 3DS_2_0 requiere homologación Android y una revisión posterior del bloqueo MOBILE_VALIDATED. Nunca inferir capacidad a partir de la Public Key, live_mode o el prefijo APP_USR.

Obtener GET /movil/pagos/contexto antes de iniciar cada operación. Enviar X-Financial-Context y un Idempotency-Key UUID distinto por intención. El perfil Sandbox corregido exige el contexto en pagos y altas aunque el contrato general lo conserve opcional para otros perfiles. Persistir de manera segura el UUID, usuario, contexto original y referencias locales. Nunca sustituir el contexto de una intención previa. Tras cambio de perfil, pérdida de respuesta o reinicio, usar GET de recuperación con el UUID original. Evitar reenvíos de token, pago o alta.

| Consulta con Idempotency-Key | Tratamiento |
|---|---|
| GET /movil/pedidos/{oid}/pagos-nativos/recuperacion | Leer pago_id, estado_intento, estado, estado_pedido, estado_reserva, operacion_incierta y puede_reintentar. |
| GET /movil/cartera/tarjetas/recuperacion | CONFIRMADA permite mostrar la tarjeta. ELIMINADA y SIN_ENVIO_TARJETA finalizan la intención sin tarjeta. INCIERTA requiere revisión. |

SIN_ENVIO_TARJETA identifica una verificación supervisada de que no se inició Cards. El Customer pudo existir. Actualizar la cartera y solicitar consentimiento, UUID y token nuevos para otra alta. Nunca traducir este estado en CERRADA_SIN_ENVIO de REC-01. Con 404 o 409 no deducir ausencia de envío. Conservar la intención y seguir el procedimiento de resolución original solo dentro del mismo contexto.

## Desafío 3DS 2.0

Con CHALLENGE_PENDIENTE, sin capacidad habilitada, mostrar verificación pendiente y permitir consultar. Evitar un segundo cobro. Con capacidad habilitada y reserva ACTIVA, iniciar una sesión autenticada mediante POST /movil/pedidos/{oid}/pagos-nativos/{pid}/3ds, sin cuerpo, con el UUID original. La petición consulta la Order mediante GET. El backend procesa el estado verificado y puede actualizar el pago local.

- HTTP 200 entrega text/html con iframe y X-3DS-Expires-At en ISO 8601. Aplicar el procedimiento Android de este contrato antes de presentar la página. El Bearer solo se envía al origen del backend. Bloquear navegación superior externa, interfaces JavaScript nativas, depuración, almacenamiento persistente, capturas de telemetría y registro de cuerpos o URL.
- El límite local es el menor de ambos vencimientos comerciales y 40 minutos desde el inicio más temprano entre pago local y Order. Es conservador si la URL se creó después. Cerrar la vista al vencer. El servidor vuelve a verificar cada apertura. Nunca ampliar la reserva ni interpretar un reloj local como rechazo.
- Cerrar, volver o completar el iframe solo inicia una consulta. Al reanudar, recuperar primero la intención. Si el desafío persiste, repetir la consulta 3ds para refrescar desde MP. Una respuesta 204 requiere consultar nuevamente el estado interno. No enviar resultados visuales al servidor. Los webhooks autenticados también actualizan el estado.
- HTTP 401 requiere renovar la sesión. 403/404 impiden continuar. 409 requiere releer el estado. Respetar 429 y reintentar consultas con espera progresiva. Ante 503 o desconexión, conservar el UUID y mostrar verificación pendiente.
- Mostrar pedido confirmado únicamente con pago APROBADO y pedido CONFIRMADO. Una aprobación en revisión comercial requiere soporte. Permitir una nueva intención únicamente cuando el servidor devuelva puede_reintentar=true.

## Transporte y origen en Android

1. Ejecutar el POST con el cliente HTTP nativo autenticado, TLS validado y destino exacto del backend configurado. Rechazar redirecciones, desactivar caché y trazas de cuerpo. Mantener el Bearer exclusivamente en esa petición. No inyectarlo en WebView, cookies, parámetros, JavaScript, puentes, deep links ni encabezados globales. Nunca abrir directamente la URL bancaria.
2. Clasificar primero por código HTTP y tipo MIME sin parámetros. Aceptar solo 200 text/html UTF-8 con vigencia futura, no-store, CSP restrictiva, no-referrer y nosniff. Rechazar respuestas sin estas protecciones. Verificar que CSP limita frame-src al origen exacto https://www.mercadopago.com.mx y conserva default-src, frame-ancestors, base-uri y form-action en 'none'. Exigir resultados inequívocos ante encabezados duplicados.
3. En una WebView dedicada, navegar al documento principal mediante GET sintético de una sola utilización, con ruta aleatoria y origen HTTPS exclusivo controlado por el equipo, separado del backend y de toda sesión web. Interceptar exclusivamente esa navegación principal exacta en shouldInterceptRequest. Entregar los bytes en memoria mediante WebResourceResponse con MIME text/html, codificación UTF-8, estado 200 y los encabezados originales de protección indicados arriba, incluidos Cache-Control y X-3DS-Expires-At. No copiar Set-Cookie ni encabezados de autenticación. No permitir salida a la red del origen sintético si falla la interceptación. Eliminar la respuesta en memoria al consumirla o vencer. No usar loadData, loadDataWithBaseURL ni loadHtmlString para reproducir la respuesta. Definir una base HTTPS por sí solo no reproduce los encabezados HTTP.
4. Mantener el iframe original bajo CSP. No interceptar tráfico bancario para añadir credenciales. Bloquear navegación principal posterior, ventanas emergentes, contenido mixto, acceso local y errores de TLS. Aislar el perfil de navegación, sin sesión de la aplicación, caché persistente ni depuración. Destruir vista y perfil efímero al cerrar, cambiar de cuenta o vencer. Si el motor o plugin no garantiza estas condiciones, mantener bloqueada la funcionalidad.
5. Antes de usar Sandbox, probar con datos sintéticos que un iframe de origen ajeno queda bloqueado, que una recarga no reutiliza HTML, que no se recupera desde caché sin conexión y que una redirección no recibe el Bearer. Verificar en el dispositivo el origen efectivo y la aplicación de CSP. No capturar HTML ni URL del desafío real.

Referencias Android [WebResourceResponse con encabezados](https://developer.android.com/reference/android/webkit/WebResourceResponse), [WebViewClient](https://developer.android.com/reference/android/webkit/WebViewClient) y [origen de WebView](https://developer.android.com/reference/android/webkit/WebView).

## Contrato HTTP del POST 3ds

| Estado | Contenido | Acción |
|---|---|---|
| 200 | text/html con iframe y controles anteriores | Presentar únicamente tras validar. |
| 204 | Sin cuerpo | Releer el pago. No decodificar JSON. |
| 401, 403, 404, 409, 422, 429, 500, 503 | application/json con detail de texto. Un conflicto de base de datos puede incluir codigo. | Tratar como error y conservar el UUID. Nunca renderizar. |

Un 422 indica parámetros o encabezados inválidos. Un 500 exige consultar el estado antes de decidir. Si un proxy devuelve HTML de error, otro MIME o un código desconocido, descartar el cuerpo y mantener el pago pendiente de consulta. Ninguna respuesta del navegador acredita el pago.

## Homologación física propuesta, aún sin habilitar

Mantener MOBILE_VALIDATED=False. En una revisión autorizada, introducir una excepción de laboratorio temporal en una función común para capacidades y POST 3ds. Evaluarla solo en Staging. Exigir simultáneamente ambiente financiero test, perfil nativo exacto del runbook, homologación aislada, pagos nativos habilitados, restricción QA activa, actor autenticado en la intersección de la lista QA y una lista específica 3DS no vacía, interruptor explícito apagado por defecto y ventana UTC de hasta dos horas. Denegar por defecto si falta cualquier condición. Mantener las comprobaciones normales de pertenencia, UUID, cuota, reserva y GET de Order. Fuera de Staging, la excepción siempre es falsa. Rechazar la configuración de laboratorio en Production al arrancar.

Distribuir la compilación de homologación solo a esos usuarios. Una versión o encabezado enviado por el cliente nunca autoriza el acceso. Antes de abrir la ventana, verificar denegación para Production, usuario ajeno, lista vacía, perfil incorrecto y ventana vencida en ambas rutas. Al finalizar, apagar el interruptor, retirar la lista, comprobar NO_DISPONIBLE y rechazo del POST, y retirar la excepción tras la homologación. La revocación impide presentar nuevos desafíos, pero no invalida una URL ya emitida. Mantener la vigilancia de notificaciones y conciliación. El bloqueo permanente solo cambia en una revisión posterior con evidencia física.

Antes de levantar el bloqueo, validar en Android el iframe, cookies, navegación bancaria, restauración, pérdida de red, expiración de reserva y los escenarios APRO-CHOK y OTHE-CHNO. Verificar el origen mexicano y la ruta devuelta por MP en el perfil real. La lista local es deliberadamente restrictiva.

Referencia oficial de Mercado Pago [3DS con Orders](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/payment-management/integrate-3ds).
