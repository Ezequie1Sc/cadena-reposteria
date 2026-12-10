# Diagnóstico inicial del checkout móvil

Actualización V3.5.1 del 10 de diciembre. La descripción del fallo de cancelación y de la repetición del POST corresponde a V3.5.0. El vencimiento ahora consulta la operación, registra la incertidumbre y libera la reserva comercial. La recuperación sin ID usa búsqueda por referencia y validación individual. Los resultados sintéticos del código corregido se detallan en el [informe de pruebas](TEST_REPORT_V3.5.1.md). La causa particular del pedido 7 y pago 25 sigue sin atribuirse.

Auditoría local del 9 de diciembre de 2026, sobre el commit `bce2fc3`. El árbol del backend coincide con el de la referencia local `origin/main` en `b8d46bd`. El binario desplegado queda por verificar.

## Persistencia y recuperación

`checkout.reserve` persiste pago, intento en CREANDO, UUID y cuerpo de Orders antes de la llamada HTTP. `checkout.start` confirma la lectura local antes de contactar al proveedor. `mp_orders.create` valida estructura, identidad, importe y enlace antes de devolver el ID al llamador. Si el proveedor creó una order pero la URL falta o falla la validación, el ID recibido se pierde para la recuperación local. Un timeout o un reinicio antes de la segunda confirmación también dejan CREANDO.

`checkout_routes.latest` filtra por pedido y cliente, y por pago cuando se especifica. Una lectura repetida devuelve el mismo estado local. El POST existente permite repetir el UUID y el cuerpo persistidos mientras el pago esté pendiente y vigente. Los fallos HTTP del proveedor se traducen en un 503 genérico. El contrato vigente carece de una acción explícita que permita al móvil distinguir cuándo dejar de consultar e iniciar recuperación.

## Incidente observado

Los GET compartidos son compatibles con este mecanismo. Falta evidencia para atribuir el caso 7/25 a un timeout, rechazo de credenciales, fallo de persistencia, URL ausente, validación del dominio o selección incorrecta de pedido en el móvil. La revisión del GET descarta una búsqueda global del último pago en esa ruta. Un ID anterior enviado por el mismo cliente sigue siendo válido para consultar su pedido anterior.

## Riesgo financiero

`scripts.expire_mobile_reservations` llama a `expire_sales`. Al vencer la reserva, `cancel_locked` marca CANCELADO el pago local PENDIENTE o EN_PROCESO, incluso cuando el proveedor podría haber recibido la order y su resultado siga siendo incierto. El webhook de aprobación tardía registra APROBACION_NO_APLICABLE para revisión. Esto conserva evidencia y evita confirmar una venta sin reserva, pero el estado CANCELADO mostrado al cliente puede provenir únicamente del reloj local. Corregir la semántica también para operaciones históricas requiere una decisión sobre su tratamiento. La auditoría no ejecutó el proceso sobre datos comerciales.

Una nueva operación con identidad diferente podría coexistir con una order anterior cuyo resultado se desconoce. Para una recuperación por búsqueda, verificar la identidad del vendedor, aplicación, moneda, importe y referencia antes de asociar el resultado. Una respuesta vacía o ambigua exige conservar la incertidumbre. Evaluar los cambios de asociación de operaciones históricas antes de habilitarlos.

## Evidencia posterior a la auditoría estática

En PostgreSQL 18, dos trabajadores reservaron el mismo pago. Una sesión nueva leyó dos veces la fila confirmada antes de la persistencia de la respuesta. En ambas lecturas se observó PENDIENTE / CREANDO con URL nula. En otra prueba, el transporte HTTP simulado devolvió un ID verificable y omitió checkout_url. El POST devolvió 503, el GET mostró el intento recuperable y el siguiente POST móvil obtuvo la URL con un GET al proveedor. Se registraron exactamente una creación y una consulta externas simuladas. La prueba con tres importes distintos comprobó que cada pedido recupera su propio pago y devuelve 404 para IDs de pagos anteriores.

La elegibilidad de cotización se evalúa en mobile.service.method_available y offer. La configuración valida IDs, secretos presentes y URLs cuando se habilita Mercado Pago. El estado de la cuenta y sus permisos reales pueden cambiar externamente; la cotización no llama al proveedor para verificar credenciales. Una sucursal, dirección o reserva incompatible puede impedir la oferta aunque la cuenta esté habilitada.
