# Diagnóstico de solo lectura del pedido 7 y pago 25

Ejecutar con un rol de lectura autorizado. Usar la misma instantánea para consultar pedido, pago y eventos. Las columnas booleanas evitan exponer el enlace, las referencias, los identificadores del proveedor y el cuerpo de creación.

```sql
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;
SELECT o.id AS pedido, o.estado AS estado_pedido, v.estado AS estado_venta,
       v.vence_at AS fin_reserva, p.id AS pago, p.monto, p.moneda,
       p.created_at, p.updated_at, p.fecha_vencimiento, p.estado AS estado_pago,
       i.estado AS estado_checkout, i.actualizado AS version_proveedor,
       i.orden_externa IS NOT NULL AS tiene_order,
       i.preferencia IS NOT NULL AS tiene_preferencia,
       i.clave_orden IS NOT NULL AS tiene_clave_orders,
       i.solicitud_orden IS NOT NULL AS tiene_cuerpo,
       NULLIF(i.checkout_url, '') IS NOT NULL AS tiene_url
FROM public.pedidos o
JOIN public.ventas v ON v.pedido_id = o.id
JOIN public.pagos p ON p.venta_id = v.id
LEFT JOIN gestion_interna.intentos_mp i ON i.pago_id = p.id
WHERE o.id = 7 AND p.id = 25;

SELECT version, estado, resultado, moneda, monto, reembolsado,
       resuelto_at IS NOT NULL AS revisado
FROM gestion_interna.eventos_mp WHERE pago_id = 25 ORDER BY version;

SELECT created_at, estado, anterior,
       motivo IN ('Reserva vencida; conciliar con Mercado Pago',
                  'Reserva vencida; revisión comercial y financiera') AS vencimiento_conciliable
FROM public.historial_comercial WHERE recurso = 'PAGO' AND recurso_id = 25
ORDER BY id;

SELECT created_at, anterior, estado FROM public.historial_comercial
WHERE recurso = 'RESERVA_MP' AND recurso_id = 25 ORDER BY id;

SELECT m.tipo, m.cantidad, m.cantidad_anterior, m.cantidad_nueva
FROM public.movimientos_inventario m
WHERE (m.referencia_tipo = 'PEDIDO' AND m.referencia_id = 7)
   OR (m.referencia_tipo = 'VENTA' AND m.referencia_id IN
       (SELECT v.id FROM public.ventas v JOIN public.pagos p ON p.venta_id = v.id
        WHERE v.pedido_id = 7 AND p.id = 25))
ORDER BY m.id;
ROLLBACK;
```

Una consulta sin filas requiere comprobar la asociación entre pedido y pago. La ausencia de eventos locales deja abierto el resultado externo. La fecha límite describe la vigencia de la reserva comercial. Para verificar los movimientos físicos se necesita además el historial de inventario asociado a la venta. El diagnóstico del incidente sigue pendiente de evidencia autorizada.
