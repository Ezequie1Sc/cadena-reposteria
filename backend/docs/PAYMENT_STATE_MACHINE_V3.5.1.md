# Estados del checkout y del pago

| Evidencia | Registro y efecto |
|---|---|
| Reserva confirmada localmente | Pago PENDIENTE, intento CREANDO, UUID y cuerpo persistidos. |
| Order verificada y enlace válido | Guardar ID y URL. CREANDO pasa a PENDIENTE. |
| ID verificado y enlace ausente | Conservar ID y estado financiero. El POST posterior consulta la order. |
| Respuesta perdida sin ID | Buscar por referencia y fechas; exigir una sola coincidencia y verificarla por ID. Una búsqueda indeterminada pasa a CONCILIACION y bloquea el reenvío móvil. |
| Pendiente o en proceso en proveedor | Aplicar el estado verificado conforme al orden de versiones. |
| Acreditación comprobada con reserva vigente | Confirmar venta y pedido y emitir ticket en una transacción. |
| Reserva vencida con resultado incierto | Consultar al proveedor. Liberar el stock según las reglas comerciales. Conservar PENDIENTE o EN_PROCESO y registrar un motivo de conciliación en historial_comercial. |
| Cancelación verificada del proveedor | Registrar CANCELADO financiero. El job puede cerrar la reserva. |
| Acreditación tardía | Para recogida elegible se utiliza la reserva todavía materializada o se vuelve a comprobar y descontar stock liberado. Se confirma la misma venta y se genera un ticket. Ante entrega a domicilio, pedido no recuperable, ticket previo o stock insuficiente, registrar APROBACION_NO_APLICABLE para revisión. |
| Reembolso, disputa o contracargo | Registrar la situación financiera y aplicar los controles de revisión existentes. |

El GET expone estado_pedido (pedido), estado_reserva (ACTIVA, VENCIDA antes de cerrar, CERRADA o APLICADA), estado (pago) y estado_checkout (intento). Este último conserva los valores históricos reflejados desde el proveedor y añade CONCILIACION. Un cobro acreditado sin posibilidad de cumplimiento queda registrado con el estado oficial, versión e importe en eventos_mp. Cuando el índice de pago activo lo permite, pagos.estado pasa también a APROBADO. El móvil prioriza REVISION aun con un pago acreditado. Una resolución administrativa deja constancia de la gestión y no mueve dinero ni existencias.
