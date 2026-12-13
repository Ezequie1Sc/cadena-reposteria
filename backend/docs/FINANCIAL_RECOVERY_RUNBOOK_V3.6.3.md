# Incidentes financieros · Procedimiento de soporte

## Contención

Soporte registra folio, horas UTC, operación, identificadores internos mínimos, origen y síntoma. Verificar titularidad antes de mostrar información. No pedir capturas de tarjeta, tokens, credenciales ni logs crudos. Congelar reenvíos del cliente. Conservar evidencias con acceso restringido.

## Decisión

1. El cliente autenticado consulta el GET correspondiente. Si falta evidencia, comprobar que es el mismo journal, base y perfil. Con contexto original verificable y sin intento recuperable, solicitar el cierre bajo el [contrato](FINANCIAL_RECOVERY_CONTRACT_V3.6.3.md). Un 409 no habilita cobro.
2. Operaciones financieras autorizadas correlaciona usuario, pedido, venta, reserva, intento, UUID, referencia, producto, perfil original, orden, pago externo, monto, moneda y versión. Si falta contexto histórico, detenerse. No cambiar credenciales para forzar correspondencia.
3. Solo tras autorización operativa, el responsable puede ejecutar en el entorno correcto `python -m scripts.reconcile_mobile_payment --pago-id <id>`. Consulta al proveedor y puede modificar la base. No es un diagnóstico de solo lectura. Resultado ambiguo, discrepancias o varios resultados requieren escalamiento al vendedor y al proveedor. El job de vencimientos tiene comportamiento separado y puede cancelar Orders alojadas.
4. Comparar evento y estado comercial. Confirmar venta, ticket, inventario y reserva por separado. Aprobación no aplicable, duplicidad o devolución requieren intervención del responsable financiero. No forzar aprobación ni liberar stock manualmente.
5. En cartera contrastar customer, aplicación, vendedor, ambiente, tarjeta y referencia_confirmar. Si existe alta sin vínculo o customer CREANDO, conservar bloqueo y escalar a ingeniería y proveedor. No repetir POST, borrar tarjetas ni inferir identidad por últimos cuatro. No hay herramienta general para vincular manualmente una tarjeta incierta.
6. El administrador autorizado puede consultar GET /administracion/pagos/mercado-pago/eventos y documentar la resolución mediante PUT /administracion/pagos/mercado-pago/resolucion con pago_externo, version y resolucion. Este acto puede levantar la revisión que bloquea otros intentos. Requiere evidencia verificable y aprobación financiera previa. Nunca usarlo como atajo ante un resultado desconocido.

## Cierre

Registrar responsable, aprobador, referencia del comprobante, estado anterior y posterior, cantidades y resultado de conciliación en el sistema restringido. Cerrar solo con respuesta terminal válida y efecto comercial coherente o cierre duradero sin envío. Ante pérdida de claves por restauración, desactivar escrituras financieras y reconstruir continuidad antes de reabrir. No se ejecutó ningún paso remoto.
