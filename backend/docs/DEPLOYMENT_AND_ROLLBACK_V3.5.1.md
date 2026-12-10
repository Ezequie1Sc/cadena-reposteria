# Preparación de despliegue y rollback

**Publicación pendiente de prueba funcional externa y autorización de despliegue.** El código reutiliza el esquema `d35000100001`. Usar el respaldo de la versión anterior y comprobar el commit desplegado y la posibilidad de restauración antes de autorizar cualquier publicación.

| Variable | Formato y ejemplo sintético | Requisito y efecto de omisión |
|---|---|---|
| MERCADO_PAGO_ENABLED | booleano, false | Opcional. Por defecto, checkout deshabilitado. |
| MERCADO_PAGO_ACCESS_TOKEN | cadena secreta del vendedor | Exigida cuando se habilita. Ausencia impide cargar Settings. |
| MERCADO_PAGO_WEBHOOK_SECRET | cadena secreta de firma de la aplicación | Exigida cuando se habilita. Ausencia impide cargar Settings. |
| MERCADO_PAGO_COLLECTOR_ID | entero positivo, 42 | Exigido cuando se habilita. Se coteja con la cuenta receptora. |
| MERCADO_PAGO_APPLICATION_ID | entero positivo, 99 | Exigido cuando se habilita. Se coteja con integration_data.application_id. |
| MERCADO_PAGO_NOTIFICATION_URL | https://api.example.invalid/webhooks/mercado-pago | Exigida cuando se habilita. Configurar también el destino en la aplicación del proveedor. |
| MERCADO_PAGO_SUCCESS_URL | https://shop.example.invalid/retorno/exito | Exigida cuando se habilita. Se incluye en config.online. |
| MERCADO_PAGO_PENDING_URL | https://shop.example.invalid/retorno/pendiente | Exigida cuando se habilita. Se incluye en config.online. |
| MERCADO_PAGO_FAILURE_URL | https://shop.example.invalid/retorno/error | Exigida cuando se habilita. Se incluye en config.online. |

Settings valida presencia y formato de IDs y URLs. Los cuatro enlaces requieren HTTPS, hostname y ausencia de credenciales, fragmentos y parámetros. La habilitación efectiva del producto y la pertenencia de cada secreto al ambiente elegido requieren verificación del operador. El cliente HTTP tiene timeout de ocho segundos. Conservar GOOGLE_CLIENT_IDS, GOOGLE_PRESENTER_IDS, GOOGLE_REQUIRE_NONCE=true y la configuración vigente de sesiones y JWT.

1. Obtener autorización de publicación y confirmar rama, commit, root `backend` y estado del despliegue automático. Revisar los intentos abiertos y preservar sus claves, IDs y solicitudes.
2. En staging autorizado, usar `python -m pip install -r requirements.txt` como build y `python -m uvicorn app.main:app --host 0.0.0.0 --port "$PORT"` como start. El parche actual carece de migración nueva.
3. Verificar `GET /health`, `GET /health/database` con administrador, versión y 130 rutas OpenAPI con administración habilitada. Probar el desafío Google, una sesión renovable, el catálogo manual y una cotización para recogida.
4. En un ambiente Mercado Pago de pruebas previamente autorizado, abrir un checkout desde el móvil, completar una compra de prueba, verificar webhook, consulta oficial, una venta, un ticket y movimientos de inventario. Repetir el GET y el retorno. Autorizar producción por separado después de resolver las discrepancias.
5. Si la regresión obliga a rollback, volver a desplegar el commit exacto previamente operativo. Conservar la base y los intentos pendientes, mantener el receptor de webhooks y revisar operaciones inciertas por referencia. El frontend debe tolerar que desaparezca accion al volver a V3.5.0. El rollback de aplicación no revierte operaciones del proveedor.

Coordinar el job de reservas con el cambio de versión. La implementación nueva confirma cada venta por separado, consulta Orders o Payments antes del cierre y puede cancelar una order impaga elegible. Probar en sandbox una cancelación que compita con un pago y un timeout tras la cancelación. Al revertir, pausar el job anterior y el inicio de intentos afectados hasta conciliar los registros con CONCILIACION, ventas cerradas con pagos pendientes y aprobaciones sin cumplimiento. V3.5.0 podría volver a emitir el POST de creación en esos casos. Una vuelta de código conserva las liberaciones de stock y cancelaciones externas ya efectuadas.

## Compra de aceptación externa en ambiente aislado

Procedimiento pendiente de ejecución. Requiere autorización específica para el ambiente de prueba. Registrar el commit, la versión de API y las horas del ensayo. Usar una base exclusiva de pruebas, stock sintético conocido y una URL HTTPS de webhook que llegue únicamente a ese backend. El operador verifica en el portal la aplicación, el vendedor mexicano de prueba, sus credenciales, el comprador de prueba separado y el secreto de firma. Obtener los datos vigentes de la tarjeta de prueba en la [guía oficial de Mercado Pago México](https://www.mercadopago.com.mx/developers/es/docs/checkout-pro-orders/integration-test/test-purchase-with-card).

1. **Crear una compra independiente.** Anotar existencias iniciales por producto. Con el comprador sintético autenticado, enviar POST /movil/cotizaciones para recogida con MERCADO_PAGO y confirmar con POST /movil/checkout y una clave nueva de pedido. Anotar cotización, pedido, importe, moneda y existencias tras la reserva.
2. **Obtener el enlace.** Enviar POST /movil/pedidos/{oid}/checkout-pro con una clave propia del intento. Guardar pedido y pago. Exigir ABRIR_CHECKOUT y una URL HTTPS admitida. Con RECUPERAR_CHECKOUT retomar la misma operación; con REVISION detener la compra y documentar el caso.
3. **Pagar en el sitio alojado.** Abrir el enlace devuelto en el navegador del dispositivo. Comprobar el dominio y el importe y elegir el resultado aprobado con el comprador y la tarjeta de prueba oficiales. Introducir los datos exclusivamente en Mercado Pago. Anotar la hora de retorno.
4. **Verificar acreditación y cumplimiento.** En el portal de prueba comprobar la entrega del webhook firmado al destino previsto. Correlacionar el evento con la lectura oficial de la order por el backend, el vendedor, la aplicación, la referencia, MXN y el importe. Consultar GET /movil/pedidos/{oid}/checkout-pro?pago_id={pid} y el pedido. Esperar APROBADO, pedido CONFIRMADO y reserva APLICADA. El retorno del navegador por sí solo deja la prueba pendiente.
5. **Comprobar unicidad.** En la base aislada, contar por pedido una venta y por venta un ticket. Comparar cantidades por producto con la reserva y el stock inicial. Repetir GET, reiniciar el cliente y usar la opción de reentrega del portal si está disponible. Verificar los mismos identificadores, importes y cantidades después de cada lectura o notificación duplicada.
6. **Probar respuesta perdida en otra compra sintética.** En el transporte de prueba del backend, dejar que salga la primera creación y descartar solo su respuesta antes de persistir el ID. Restaurar el transporte. Retomar el mismo pedido con la misma clave. Verificar en el portal y en los registros sanitizados una sola creación y la búsqueda por referencia seguida de consulta por ID. Medir cuánto tarda la order en aparecer y si su GET devuelve checkout_url.
7. **Conciliar la incertidumbre.** Si la búsqueda todavía carece de coincidencia única, comprobar REVISION y que nuevos toques no generen otra order. Con autorización operativa, ejecutar python -m scripts.reconcile_mobile_payment --pago-id ID usando el ID sintético de este ensayo. Verificar el resultado financiero y el historial. Para una reserva que vence, comprobar liberación única de stock, cancelación solo tras confirmación oficial o pago todavía incierto. Si llega una aprobación tardía, verificar recuperación de la misma venta de recogida o incidencia administrativa justificada.

Conservar como evidencia IDs sintéticos locales, tiempos, códigos HTTP, estados y conteos antes y después. Excluir tokens, firmas, datos de tarjeta y URLs de checkout. Cerrar la aceptación cuando cada resultado esté documentado y no queden discrepancias de dinero, venta, ticket o inventario.
