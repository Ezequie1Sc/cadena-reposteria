# DulceGestión Backend V3.5.1 · candidato de Checkout Reliability & Recovery

**Implementación local de la política financiera autorizada.** El backend recupera la URL de una order verificada, busca una order cuya respuesta se perdió y conserva la incertidumbre financiera cuando vence la reserva. El recorrido real con Mercado Pago queda pendiente de validación externa. El incidente concreto del pedido 7 y pago 25 sigue abierto.

## Cambios de implementación

| Archivo | Cambio |
|---|---|
| app/modules/payments/mp_orders.py | obtain decide entre creación idempotente y lectura por ID, compara identidad, referencia e importe y devuelve la respuesta verificada. |
| app/modules/payments/checkout.py | start guarda el ID antes de validar el enlace. overview vuelve a validar enlaces persistidos e indica la acción del cliente. |
| app/modules/payments/checkout_routes.py | CheckoutResponse añade accion a las dos operaciones móviles de checkout. |
| app/main.py | La API anuncia 3.5.1. El esquema servido y el archivo exportado se cotejaron en el mismo perfil administrativo. |
| app/modules/payments/mercado_pago.py | checkout_link comprueba caracteres y autoridad. request registra método, familia del producto, código y duración sin contenido financiero. |
| tests/commercial/test_checkout_pro.py | Recuperación tras respuesta sin URL, URLs inseguras, errores del proveedor y tres compras independientes. |
| tests/integration/test_commerce_concurrency.py | Dos lecturas locales desde una sesión nueva reproducen CREANDO y pago pendiente después de una reserva interrumpida. |
| .gitignore | Excepciones para versionar los entregables solicitados dentro de docs. |
| app/modules/sales/service.py | expire_sales consulta al proveedor antes del cierre y confirma cada venta bajo bloqueo. cancel_locked conserva el pago incierto al liberar inventario por vencimiento. |
| scripts/reconcile_mobile_payment.py | Consulta oficial de un caso por pago_id para personal operativo autorizado. |
| app/modules/payments/checkout.py | reconcile_attempt consulta Orders o Payments históricos. recoverable_reservation comprueba recogida, estados, sucursal, productos, ticket y existencias. apply_payment acredita o registra la incidencia. |

## Contrato, esquema y compatibilidad

Se conserva Checkout Pro Orders para operaciones nuevas y la lectura de Preferences para el historial. Se reutilizan la fila del intento, historial comercial, eventos financieros, índices existentes y transacciones PostgreSQL. El head de Alembic sigue siendo d35000100001. Los clientes anteriores pueden seguir leyendo pago_id, estado, estado_checkout, checkout_url y vence. Flutter V3.1.2 debe atender accion, estado_pedido y estado_reserva y persistir claves por compra.

El contrato se genera desde app.openapi() en el perfil administrativo de 130 rutas. El JSON anterior guardado en docs tenía 122 rutas porque se exportó con otro perfil. Las nuevas propiedades de CheckoutResponse son aditivas. Véase el informe de pruebas para la comparación reproducida entre perfiles equivalentes.

## Git y propuesta de commits

La suite final de la versión 3.5.1 aprobó 1.804 pruebas, con cero fallos, errores u omisiones en 278,17 segundos. La verificación HTTP en Uvicorn devolvió 200 en /health y un OpenAPI idéntico al exportado. Los 12 entregables se encuentran en docs. La aceptación externa de Mercado Pago sigue pendiente.

Base local bce2fc3, idéntica en backend al main público b8d46bd. Se verificaron ambas referencias con ls-remote. Rama local fix/backend-v3.5.1-checkout-recovery. Respaldo ZIP de los archivos versionados en .dg-recovery/backend-351-baseline.zip, verificado por CRC y SHA-256: 7e1d78077fd060ef2019eaecb9568384c51826f37d2517ec7904f9d903258c36.

La publicación de la rama agrupa los cambios en cuatro commits.

1. Recuperación de Orders y verificación del enlace.
2. Conciliación y vencimiento de reservas con protección del inventario.
3. Pruebas de recuperación, aislamiento y concurrencia financiera.
4. Versión, contrato y documentación de liberación.

## Material para revisión

Consultar el [análisis causal](CHECKOUT_ROOT_CAUSE_ANALYSIS.md), la [compatibilidad del producto](MERCADO_PAGO_PRODUCT_COMPATIBILITY.md), la [guía de recuperación](MERCADO_PAGO_RECOVERY_GUIDE.md), los [estados](PAYMENT_STATE_MACHINE_V3.5.1.md), la [idempotencia](PAYMENT_IDEMPOTENCY_V3.5.1.md), las [consultas de diagnóstico](PAYMENT_INCIDENT_DIAGNOSTICS.md), el [informe de pruebas](TEST_REPORT_V3.5.1.md), la [validación de seguridad](SECURITY_VALIDATION_V3.5.1.md), el [OpenAPI del candidato](DulceGestion-Backend-V3.5.1-OpenAPI.json), la [integración móvil](MOBILE_API_INTEGRATION_V3.5.1.md) y el [procedimiento de despliegue y rollback](DEPLOYMENT_AND_ROLLBACK_V3.5.1.md).
