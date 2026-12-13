> Para la candidata 3.6.3 consultar [la guía vigente](docs/FINANCIAL_RECOVERY_ARCHITECTURE_V3.6.3.md). El contenido anterior se conserva como referencia histórica.

# Esquema y relaciones

El modelo divide los datos comerciales públicos gestionados por FastAPI y las extensiones privadas en gestion_interna. Las referencias se implementan con claves foráneas.

| Estructura | Relación e invariantes |
|---|---|
| usuarios, empleados, credencial_acceso, auditoria_acceso | Un empleado se vincula al usuario, sucursal y número histórico. El código presencial tiene propósito, hash HMAC, vencimiento, intentos y consumo. |
| acceso_empleado_pos | Una fila por usuario con baja, suspensión y cuatro permisos. V3.2 materializa los permisos efectivos históricos durante la migración. Una fila ausente deniega todas las operaciones. Repartir requiere asignación explícita. |
| productos, inventarios, movimientos_inventario | Un producto central y una fila por sucursal; asignado y cantidad controlan la disponibilidad. El bloqueo de la fila serializa reservas y ventas. |
| cajas, sesiones_caja, movimientos_caja, cobros_pos, carritos_pos, devoluciones_pos | Persistencia V3. Un turno abierto por empleado y caja; ventas netas en efectivo incrementan el saldo físico. |
| domicilios_cliente | FK al cliente. JSON validado de dirección y coordenadas. Índice único parcial permite a lo sumo una dirección predeterminada por cliente. |
| configuracion_reparto | Una política JSON validada por sucursal. Contiene zona horaria IANA, horarios, cobertura, tarifas y opciones de cobro. Su ausencia deshabilita el reparto. |
| cotizaciones_movil | Cliente, solicitud, oferta histórica JSON, vencimiento. Importes serializados como cadenas decimales. La oferta incluye conceptos, tarifa aplicada, coordenadas de origen y copia de dirección. |
| pedidos, detalle_pedidos, ventas, detalle_ventas | El pedido móvil reutiliza el ciclo comercial. Total incluye productos menos descuentos más envío; el detalle de producto conserva su propio precio. Una venta por pedido. |
| cumplimiento_pedido | PK/FK a pedido, cotizacion_id único, etapa logística, repartidor, efectivo recibido, cambio y efectivo pendiente de conciliar. |
| abonos_spei_movil | Referencia normalizada única y pago verificado único. Evita aplicar dos veces la misma evidencia a pedidos móviles. |
| pagos, tickets, facturas | Estado de pago independiente. Un ticket comercial por venta. La facturación fiscal mantiene sus contratos anteriores. |
| historial_comercial, operaciones_idempotentes | Eventos con actor y momento y operación con clave por usuario, huella del cuerpo y recurso resultante. |

Las consultas antiguas de pedidos conservan sus seis estados. La API móvil expone la etapa de reparto con mayor precisión, por ejemplo, EN_CAMINO cuando la vista general indica LISTO. El reporte /reportes/canales separa FISICA, RECOGIDA, DOMICILIO y EN_LINEA para registros históricos sin modalidad demostrable. Históricos sin cotización conservan sus campos originales.

La revisión d32000100001 identifica el origen USUARIO o SISTEMA del historial. Una restricción verifica la correspondencia con usuario_id. Hay índices para buscar entregas por repartidor y domicilios por cliente. Las claves de idempotencia, el turno único abierto y las restricciones financieras anteriores se conservan.
