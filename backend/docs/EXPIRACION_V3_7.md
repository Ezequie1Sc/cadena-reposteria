# Expiración financiera V3.7 en Staging

Estado inicial — código local sin programador activo. No ejecutar sobre Production. La puesta en marcha y el coste requieren autorización independiente.

## Decisión

| Alternativa | Coste y disponibilidad | Concurrencia y seguridad |
| --- | --- | --- |
| Render Cron Job independiente, elegido | Mínimo de USD 1 al mes por servicio, coste por tiempo activo. Funciona aunque duerma la API si la base y MP están disponibles. | Una ejecución programada simultánea por servicio. Comparte código con la API, sin endpoint público adicional ni sesión de administrador. |
| Programador HTTP externo | Puede caber en una cuota gratuita. Depende del arranque de la API y del tiempo de espera del cliente. | Exige custodiar y renovar una sesión administrativa o implementar otra autenticación. El endpoint existente procesa solo un lote. |
| Temporizador dentro de FastAPI | Sin servicio adicional. Se detiene con la suspensión o el reinicio de la API. | Cada réplica o worker podría iniciar otro temporizador. Requeriría elección de líder. |
| Worker permanente | Requiere cómputo continuo independiente de la API. | Útil para una cola persistente con mayor volumen. Requiere supervisar el worker y coordinar las réplicas. |

Render [suspende el servicio web gratuito](https://render.com/docs/free) tras 15 minutos sin tráfico entrante. Su [programador](https://render.com/docs/cronjobs) usa UTC, aplaza el siguiente turno si aún está activo el anterior y detiene ejecuciones a las 12 horas. Un inicio manual interrumpe el proceso activo.

## Configuración cuando se autorice

1. Publicar primero la revisión aprobada en Staging y verificar el commit. En su base aislada, obtener una sola vez el corte con `SELECT COALESCE(MAX(id), 0) FROM ventas`. Guardarlo como entero fijo en `EXPIRATION_AFTER_ID`. El corte excluye el histórico, incluidos los casos que motivaron la auditoría. No recalcular en cada ejecución ni usar cero salvo en una base vacía. Revisar el histórico por separado antes de autorizar cualquier intervención.
2. En Render seleccionar **New → Cron Job**, repositorio `Ezequie1Sc/cadena-reposteria`, rama que sirva la revisión aprobada de Staging, nombre `dulcegestion-expiration-staging`, misma región y versión de Python que la API, instancia Starter, runtime Python, Root Directory `backend`, Auto-Deploy desactivado. Verificar el SHA en cada actualización.
3. Build Command `pip install -r requirements.txt`. Schedule `*/5 * * * *`. Usar este Command desde la raíz configurada para que Python encuentre el módulo app.

   ```sh
   python -m scripts.expire_mobile_reservations --scheduled-after-id "${EXPIRATION_AFTER_ID:?missing cutoff}" --limit 25
   ```

4. Usar la configuración privada de la API de Staging mediante un Environment Group limitado a ese entorno. Verificar `APP_ENV=staging`, `DEBUG=false`, `MERCADO_PAGO_ENVIRONMENT=test`, `DATABASE_URL` exclusiva de Staging y el mismo `DB_TRANSACTION_POOLER`. Conservar configuración JWT, CORS, perfiles MP Pro y Native, URL, identidades y controles de Sandbox de esa revisión. No agregar credenciales de migración ni de Production. Configurar solo en el cron `EXPIRATION_AFTER_ID` y `EXPIRATION_STAGING_PROJECT_REF`. Tomar esta última del identificador de 20 caracteres del proyecto de Staging en el panel de Supabase, contrastado por separado de la URL. No derivarla automáticamente de la conexión. El comando acepta el host directo `db.<ref>.supabase.co` o el pooler `*.pooler.supabase.com` con usuario terminado en `.<ref>`. Solo admite `sslmode` como parámetro de URL. Excluye otros destinos y parámetros que podrían redirigir la conexión. El control depende de que la referencia de confianza sea correcta. Antes de consultar Orders o pagos históricos, el barrido en Staging valida también la identidad Sandbox del perfil y el titular de la credencial. Si la comprobación falla, difiere la venta.
5. Activar notificaciones de fallos del servicio. Antes de aceptar, observar dos turnos programados con datos sintéticos autorizados posteriores al corte. Verificar venta, pedido, despacho, existencias y movimientos antes y después. Una reserva vencida sin intento se cancela una vez. Una incierta se conserva. Una aprobada conserva ticket único. Comprobar que los totales confirmados excluyan los intentos fallidos. Registrar SHA, horas UTC, IDs de prueba y resultados. No ejecutar el modo manual sin corte como sustituto.

## Operación y recuperación

El límite es por página. El cron recorre IDs ascendentes hasta el máximo inicial. Un caso diferido no ocupa el primer lugar de todas las páginas. Cada venta se confirma por separado. El siguiente turno vuelve a revisar las pendientes desde el corte fijo. Los bloqueos siguen pedido, venta, pagos e inventario. No mantener una transacción abierta mientras responde MP.

* Cada `expiration_batch` registra páginas con IDs internos, revisadas, canceladas, diferidas y errores. `expiration_complete` resume los contadores. Restringir el acceso a logs. Un 404, 409 o 503 en un caso deja constancia en `expiration_deferred`, permite avanzar y produce salida 1 al finalizar. Una excepción inesperada interrumpe la ejecución. Las diferidas sin fallo técnico pueden producir salida 0.
* Alertar si falta el resumen durante 15 minutos, se repite un ID diferido tres turnos, aumenta el atraso o el proceso supera cinco minutos. Estas alertas por contenido requieren configurar monitorización de logs o revisión operativa. Si falla la base o el proveedor, revisar disponibilidad, límites, perfiles e identidad. Reanudar con el mismo corte. Evitar **Trigger Run** durante un turno activo. Para detener el mecanismo suspender el cron y comprobar la última transacción.
* Solo se libera sin pagos, con una solicitud interna de efectivo pendiente sin referencia o con todos los intentos cerrados sin cargo. Un rechazo recuperable permite reintentar antes del vencimiento. En Orders se vuelve a consultar cada intento y se contrasta versión, estado e identidad con el evento aplicado. Solo Pro en estado `created` sin actividad admite solicitar cancelación idempotente remota y consultar de nuevo. Nunca se crea una order desde el barrido.
* Una preferencia histórica puede admitir varios pagos. La consulta de un pago rechazado aislado no prueba el cierre de toda la preferencia. Mantener estos casos, SPEI pendiente, inconsistencias y aprobaciones no aplicables en [conciliación](MERCADO_PAGO_RECOVERY_GUIDE.md). Una aprobación tardía elegible con reserva aún materializada puede confirmar recogida. Una aprobación posterior al cierre definitivo queda para revisión sin reponer ni descontar otra vez. Las marcas históricas de liberación conservan su recuperación previa.

## Evidencia de cierre y conciliación

Los estados de [Checkout Pro](https://www.mercadopago.com.mx/developers/es/docs/checkout-pro-orders/payment-management/status/order-status) y [Checkout API](https://www.mercadopago.com.mx/developers/en/docs/checkout-api-orders/payment-management/status/order-status) corresponden a la order completa. Una transacción rechazada puede coexistir con una order que espera otro intento. La [consulta por ID](https://www.mercadopago.com.mx/developers/en/reference/online-payments/checkout-api/get-order/get) distingue el importe pagado acumulado del importe de cada transacción.

La siguiente política local es deliberadamente conservadora.

| Respuesta verificada | Acción del barrido |
| --- | --- |
| `failed` o `canceled` con detalle terminal reconocido, `total_paid_amount=0` y `transactions.payments=[]` | Contrastar el diario y todos los intentos antes de liberar. |
| Mismo caso con un pago fallido o cancelado | Exigir además ID, importe coincidente, detalle terminal y campo `paid_amount` informado sin cargo. Se conserva la representación histórica de Native con `paid_amount=null` y total explícito cero. |
| Total ausente, pagos omitidos, varios pagos, detalle desconocido o contradictorio, reembolso o disputa | Conservar stock y revisar. La ausencia de un campo no equivale a cero. |
| `action_required/waiting_retry`, autorización o procesamiento pendiente | Mantener la reserva, incluso si un intento individual falló. |
| Pro `created/created` vencida, total pagado cero, lista de pagos explícitamente vacía y sin actividad financiera | Registrar la versión consultada antes de [solicitar cancelación](https://www.mercadopago.com.mx/developers/es/reference/online-payments/checkout-pro/cancel-order/post). Consultar nuevamente el mismo recurso. Exigir una versión posterior para aceptar el cierre. |

Una respuesta parcial de creación puede seguir permitiendo abrir el checkout dentro de su ventana. Si la consulta detallada continúa omitiendo la evidencia exigida, la reserva queda diferida. En una venta pendiente con intentos MP, las rutas de cancelación manual devuelven 409 sin evidencia financiera. Usar conciliación y expiración verificadas. El endpoint administrativo de expiración conserva su respuesta `ventas_canceladas`. Un fallo inesperado revierte la venta en curso. Las ventas anteriores quedan confirmadas en la base y el próximo barrido con el mismo corte retoma las pendientes.

## Incorporación posterior del histórico

El corte es una medida temporal de seguridad por ID, no una fecha de caducidad. Se conserva entre ejecuciones hasta que se autorice cambiarlo. Un corte C procesa únicamente ventas con ID mayor que C. No cambiarlo automáticamente ni eliminar el argumento. El comando manual y el endpoint administrativo tienen alcance propio y no heredan el corte.

1. Con autorización para revisar Staging, inventariar las ventas pendientes vencidas con ID menor o igual a C. Cruzar pedido, intentos, eventos, proveedor, ticket y movimientos por identificador. El importe por sí solo no identifica una venta. Separar las discrepancias para conciliación individual.
2. Elegir un intervalo pequeño y contiguo (N, C] y documentar todos los IDs, incluidos los aún vigentes. Obtener autorización para incluir todo el intervalo. Si hay exclusiones, conservar C hasta resolverlas. El límite de 25 controla el tamaño de página y no limita el total de ventas procesadas.
3. Con el cron suspendido y sin ejecución activa, conservar el valor anterior y cambiar solo `EXPIRATION_AFTER_ID` a N. Reanudar y verificar dos turnos. Comparar cancelaciones, diferidas, pagos, pedidos, tickets e inventario contra la revisión previa. Si hay anomalías, suspender y restituir C. Subir el corte solo detiene futuras revisiones de ese tramo y no revierte transacciones confirmadas.
4. Repetir con autorización por intervalo hasta llegar a cero si se aprueba todo el histórico. Los casos inciertos permanecen reservados para conciliación. No forzar cambios de estado ni eliminar eventos.
