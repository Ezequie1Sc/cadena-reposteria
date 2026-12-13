> Para la candidata 3.6.3 consultar [la guía vigente](FINANCIAL_RECOVERY_RUNBOOK_V3.6.3.md). El contenido anterior se conserva como referencia histórica.

# Recuperar una sesión de Checkout Pro

El GET móvil devuelve solo datos locales. Para una reserva vigente con intento incompleto, el cliente usa el POST de checkout del mismo pedido. Cuando se conoce el ID de Orders, el backend consulta ese recurso, comprueba identidad e importe y evalúa su estado. Una respuesta creada y sin dinero acreditado puede aportar el enlace. Si el recurso ya cambió de estado, se utiliza la conciliación financiera existente. La respuesta de un webhook firmado también requiere consultar al proveedor.

Cuando se desconoce el ID, el backend busca la referencia de la solicitud original en el intervalo de creación (hasta 30 días), exige una sola coincidencia en data y paging.total y consulta la order por ID. Un 409 de clave ya utilizada, una búsqueda vacía o un fallo del buscador no justifican crear otra order. En Preferences continúa la recuperación del enlace por referencia y collector. Para el resultado financiero histórico se usa el ID de pago o una búsqueda única de pagos, seguida de verificación individual.

## Conciliación administrativa

1. Identificar el pago mediante el pedido y la venta. Revisar intentos en CONCILIACION, pagos abiertos de ventas canceladas y eventos financieros pendientes. El listado de eventos incluye únicamente notificaciones o consultas con resultado registrado; un timeout puede tener solo un intento o una entrada de historial.
2. Con acceso operativo autorizado al backend, ejecutar `python -m scripts.reconcile_mobile_payment --pago-id ID` para un único caso. El comando consulta al proveedor y aplica el resultado verificado localmente. Puede confirmar una venta y un ticket si corresponde. Carece de operaciones remotas de creación, cancelación y reembolso. El job de vencimiento sí puede solicitar la cancelación de una order verificada en created sin transacciones o importes acreditados; siempre comprueba el resultado con un GET oficial.
3. Si siguen faltando evidencias, mantener el caso abierto y cotejar la referencia y ventana con el panel del vendedor. Cuando exista un evento discrepante, usar el listado y la resolución administrativa existentes para registrar la decisión y su responsable. Si hay otro pago activo, el evento conserva la aprobación adicional aunque no pueda acreditarse contra la misma venta. Coordinar el cumplimiento o la devolución mediante una decisión humana autorizada.
4. El incidente 7/25 queda exclusivamente para la guía de lectura autorizada. Este procedimiento operativo no se ejecutó sobre él.

La marca RESERVA_MP / LIBERADA en historial_comercial identifica la devolución de stock elegible para recuperación automática. El pago histórico abierto recibe esa marca si su reserva vence bajo la nueva política y cumple las condiciones comerciales. Una cancelación antigua sin esa evidencia requiere revisión. Al devolver existencias, el job mantiene el importe y la referencia originales. Una aprobación tardía sin existencias conserva los fondos como acreditados y el pedido como cancelado hasta una decisión administrativa.

Ante credenciales rechazadas, verificar el ambiente y la habilitación de la cuenta. Ante un 429 respetar el límite. Ante 5xx o timeout, conservar el pedido y el intento. Un 400 requiere revisar el contrato de la solicitud. El cliente recibe un 503 sanitizado cuando falla el proveedor. Los logs de solicitudes del proveedor registran producto, método, código HTTP y latencia sin cuerpo ni enlaces.
