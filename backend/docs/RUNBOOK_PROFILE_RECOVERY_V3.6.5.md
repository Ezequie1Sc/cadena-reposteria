# Transición supervisada del perfil Sandbox · V3.6.5

Procedimiento pendiente de autorización remota. Solo para Staging. No hay migración Alembic. Se conserva d36000300001.

## Preparación

1. Verificar la identidad del proyecto Supabase Staging, revisión, versión y servicio destino. Suspender creación de pagos, altas y escritores de fondo. Drenar procesos antiguos, incluidos los que pudieran seguir esperando Customers. Preservar las notificaciones y prever reentregas. Si no es posible garantizar la exclusión, detenerse.
2. Tomar respaldo cifrado y verificar restauración aislada. Inventariar claves_mp, operaciones_idempotentes, intentos_mp, eventos_mp, carteras_mp, altas_tarjeta_mp, tarjetas_mp, pedido, pago, venta, reserva, existencias y tickets. Guardar evidencia redactada bajo acceso restringido. Documentar operador, segunda revisión, hora UTC, referencias y SHA-256 del expediente.
3. Verificar en el panel la pareja de credenciales de prueba, cuenta vendedora, aplicación y firma del webhook de Checkout API. Confirmar perfil test, QA restringido, lista explícita de usuarios y aislamiento de Checkout Pro. No cambiar la semántica de live_mode por el prefijo APP_USR. Confirmar que Flutter envía el contexto. Mantener bloqueados los clientes incompatibles.
4. Coordinar el cambio de versión con MP_NATIVE_APPLICATION_ID=1207026765573677 y MP_NATIVE_COLLECTOR_ID=3901701453 en Staging. La identidad anterior 2493782390437208 solo sirve como procedencia histórica. La combinación incorrecta impide inicializar el perfil. Comprobar arranque, capacidades y contexto. Mantener desactivado 3DS móvil.

## Ejecución de mantenimiento

Usar una sesión nueva y exclusiva de app.db.session.SessionLocal por operación bajo el operador autorizado. Importar app.db.models y app.modules.payments.profile_recovery. No hay ruta administrativa pública. Las funciones confirman su transacción. Pasar los valores por un canal protegido sin volcarlos a consola. El parámetro evidence es el SHA-256 hexadecimal en minúsculas del expediente verificado. El operador es responsable de verificar su autenticidad, el programa comprueba su formato y registra su referencia. Nunca aportar una búsqueda vacía como constancia de no creación.

### Order

Confirmar con consulta independiente la referencia, identificadores de Order y transacción, usuario, aplicación, moneda, importe y pedido. Para el incidente inicial verificar 350.00 MXN. El contexto es el literal ya almacenado en claves_mp, sin recalcularlo. Utilizar los ID internos de pedido y pago, y el UUID de checkout_api, distinto de clave_orden.

```python
profile_recovery.recover_order(
    db, uid=usuario_id, oid=pedido_id, pid=pago_id, key=uuid_original,
    context=contexto_original, order_id=id_order, transaction_id=id_transaccion,
    evidence=sha256_expediente,
)
```

Se exige un resultado único por referencia para una Order sin vincular y se consulta el recurso exacto. La autorización MP_PERFIL se limita al intento verificado. El registro original y su contexto permanecen intactos. Si hay ambigüedad, un evento previo incompatible o una carrera, volver a consultar antes de decidir. Nunca emitir otra Order ni aplicar REC-01 a un intento admitido.

Comparar eventos, estado del pago y reserva. Una autenticación pendiente no acredita. Las aprobaciones tardías siguen la recuperación comercial existente de recogida, sujeta a disponibilidad. Si la venta no se puede confirmar, detener el cumplimiento y revisar el pago. Verificar como máximo un ticket y un único consumo neto de inventario.

### Expediente del Customer original en CREANDO

Procedimiento de solo lectura previo a cualquier decisión. No contactar a soporte sin autorización específica.

1. En el respaldo verificado o una transacción de solo lectura, ubicar cliente y cartera por usuario, vendedor y ambiente. Correlacionar el UUID de alta con claves_mp.usuario_id, pedido_id nulo, cerrada falsa, contexto literal del cliente y creada en UTC. Registrar cartera, aplicación anterior y ausencia de cliente_externo. Verificar altas_tarjeta_mp tanto por UUID como por cartera y tarjetas_mp por cartera. Si hay más de una candidata o evidencia de envío a Cards, detener esta vía.
2. Buscar en los registros originales del servicio y del proveedor alrededor de creada, empezando por cinco minutos antes y después. Ampliar a la ventana completa de reintentos y anotar desviación de relojes. Correlacionar la petición móvil de alta con POST /v1/customers, estado HTTP, marca UTC, resultado, ID de petición del proveedor si se conservó y cualquier ID de Customer de la respuesta directa. No reconstruir el cuerpo ni habilitar logs sensibles. El UUID interno del alta no se envió a Customers. El ID de la Order del pago independiente tampoco identifica al Customer.
3. Revisar la aplicación de prueba en el panel del vendedor correcto. Si hay ID respaldado por evidencia directa, consultar únicamente [GET Customer por ID](https://www.mercadopago.com.mx/developers/es/reference/online-payments/checkout-api-payments/customers/get-customer/get) bajo ese perfil. Verificar coincidencia exacta con cliente, vendedor y aplicación cuando figure. Una búsqueda por correo solo aporta candidatos. Cero resultados, 404, timeout o falta de trazas dejan el caso indeterminado.
4. Si falta la respuesta original, abrir un caso privado en [Soporte Técnico de Mercado Pago Developers](https://www.mercadopago.com.mx/developers/es/news/2025/03/03/New-Technical-Support-Section-of-Mercado-Pago) desde la cuenta responsable. Elegir la aplicación y Checkout API, incidencia de Customers en pruebas, México. Adjuntar únicamente hora y rango UTC, identificadores de aplicación y vendedor, método, ruta, HTTP y correlación disponibles. Facilitar el correo QA solo si lo solicitan por canal privado. No enviar secretos, UUID financieros, contexto, volcado, datos de tarjeta ni URL de desafío.

**Solicitud sugerida**

> Solicitamos rastrear el POST /v1/customers de Sandbox México entre [inicio UTC] y [fin UTC], aplicación 1207026765573677, vendedor 3901701453, correlación [si existe]. La cartera local quedó pendiente. Confirmen por escrito si se recibió la solicitud, su estado HTTP, código de error redactado, ID de solicitud y si hubo creación efectiva, incluso diferida. Si se creó, indiquen el Customer ID, fecha UTC y vínculo con la solicitud, aplicación y vendedor. Si no se creó, confirmen expresamente que no existe procesamiento pendiente ni creación posterior asociada a estos intentos. Si no pueden determinarlo, indiquen la limitación de retención o correlación. No solicitar ni efectuar nuevas altas, eliminaciones o cobros.

5. Conservar respuesta, número de caso, fecha, operador, segunda revisión y decisión en expediente privado redactado. Calcular SHA-256 de sus bytes definitivos y verificarlo antes de usar evidence. Si soporte no puede identificar la solicitud o el GET omite user_id, mantener CREANDO. El recuperador actual exige ese dato aunque la referencia pública no garantice su presencia. Un cambio de criterio requerirá revisión separada. Solo una creación probada y verificable o una negativa explícita que cubra todos los intentos permite continuar.

### Cartera

Confirmar CREANDO sin identificador, una sola clave de alta abierta del contexto, ausencia de altas y tarjetas y cese efectivo del proceso original. Obtener respuesta original autenticada o constancia inequívoca del proveedor asociada a esa solicitud. Si solo existe un timeout, correo coincidente o búsqueda sin resultados, dejar la cartera bloqueada.

```python
profile_recovery.recover_wallet(
    db, uid=usuario_id, wid=cartera_id, key=uuid_original, context=contexto_original,
    decision=decision_verificada, customer=id_customer_o_none, evidence=sha256_expediente,
)
```

- CUSTOMER_VERIFICADO requiere el ID corroborado de la creación original. GET Customers debe confirmar ID, correo y user_id del vendedor. Si incluye application_id debe coincidir. Si falta evidencia, escalar a MP.
- NO_CREADO_POR_MP exige confirmación expresa de no creación y customer=None. La cartera pasa a INCIERTA con una autorización de reinicio consumible una sola vez bajo bloqueo. La recuperación no envía solicitudes de alta. Una futura alta consentida necesita contexto vigente, nuevo UUID y nuevo token.

Comprobar MP_CARTERA y MP_ALTA en historial_comercial y, cuando corresponda, MP_REINICIO. La aplicación operativa cambia bajo bloqueo. El evento conserva la aplicación anterior. El UUID y contexto originales siguen en claves_mp. No borrar filas, reutilizar tokens ni cerrar las claves antiguas.

## Salida o contingencia

Verificar entrega y firma real del webhook, GET autenticado, deduplicación y ausencia de cambios en otros perfiles. Reanudar gradualmente solo tras resolver discrepancias. Si falla una comprobación, mantener suspendidas las escrituras, conservar los eventos y escalar. Después de registrar vínculos, una reversión ciega de aplicación, base o variable puede perder operaciones externas. Exigir un plan de reversión supervisado con comparación del diario y proveedor. Revisar diagnóstico mp_failure por familia, HTTP y motivo permitido, sin activar logs de cuerpos.
