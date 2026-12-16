# DulceGestión · Investigación de interoperabilidad y 3DS

Base auditada `7d78e861e3cc89819f36b25783a476639653c056` de main. Rama de trabajo `feat/backend-v3.6.6-payment-interoperability`. El contrato continúa en 3.6.5. Esta investigación no constituye homologación.

## Decisión sobre HMAC

Conservar el valor de `data.id` del query para la firma y la consulta. No convertirlo a minúsculas ni probar una segunda variante. La [guía de Checkout API Orders](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/optional-notifications) especifica el orden de los campos y remite al validador del SDK. La instrucción de minúsculas de [Wallet Connect](https://www.mercadopago.com.mx/developers/es/docs/wallet-connect/notifications?scope=prod) no es suficiente para aplicarla a Orders. Mercado Pago eliminó explícitamente esa transformación en [Python #118](https://github.com/mercadopago/sdk-python/pull/118) y [Node.js #439](https://github.com/mercadopago/sdk-nodejs/pull/439). El [test oficial de Python](https://github.com/mercadopago/sdk-python/blob/60f79c7976179351c6ca09845ebf650adff733b9/tests/test_webhook_signature_validator.py) preserva mayúsculas.

En `app/modules/payments/mercado_pago.py:126–157` se construye la plantilla pública `id:<data.id>;request-id:<x-request-id>;ts:<ts>;` en UTF-8. La conversión a segundos solo se usa para la ventana de 300 s. La firma usa el texto original de 10 o 13 dígitos, SHA-256 y comparación constante. Las rutas nativa y Pro resuelven sus propios perfiles antes de verificar. La nativa solo consulta Orders tras autenticar y conserva el ID original. El patrón actual admite órdenes ORD en mayúsculas. Un recurso en minúsculas recibido por la ruta nativa fallaría antes de la comparación, lo que no explica el registro observado.

El 401 con hmac_mismatch, desfase de 1 s y request ID de longitud 36 acredita que se alcanzó la comparación. El vendedor coincidente y pagos anteriores exitosos no demuestran que la firma de Webhooks pertenezca a la aplicación emisora. En `app/core/payment_profiles.py`, el perfil CHECKOUT_API usa exclusivamente MP_NATIVE_WEBHOOK_SECRET, sin herencia de Pro. El valor no vacío se conserva, incluidos posibles caracteres accidentales.

Prioridad de investigación

1. Verificar en entorno autorizado la aplicación emisora, su configuración de Webhooks de prueba y el secreto vigente que usa el proceso de Staging. Distinguir rotación, valor de otra aplicación y caracteres adicionales. No revelar ni registrar valores o huellas.
2. Comprobar que el destino de la aplicación nativa sea la ruta checkout-api y que se preserven data.id, x-request-id y x-signature a través del proxy. Una longitud correcta no garantiza igualdad. Revisar duplicados sin guardar los contenidos.
3. Si persiste la discrepancia, contrastar en memoria con el SDK oficial en un diagnóstico autorizado y aislado, con resultado booleano, sin usarlo como vía alternativa de aceptación. Escalar al proveedor si ambos rechazan. No alterar la ventana ni probar secretos alternativos.

## Trayectoria de la orden de prueba

La evidencia proporcionada describe 610 MXN en modo de prueba, action_required y pending_challenge con importe pagado cero. Es una fotografía pendiente de autenticación. No demuestra aprobación, rechazo definitivo, URL disponible ni estado actual de la base. El webhook rechazado no alcanza la consulta de la Order. La respuesta de creación y una conciliación autorizada por GET pueden actualizar el estado independientemente.

| Etapa | Evidencia en app/modules/payments | Consecuencia |
| --- | --- | --- |
| Creación | native_routes.py 253–314 | El POST solicita validación on_fraud_risk y liability_shift required. Valida referencia e identidad. Una excepción HTTP puede dejar CONCILIACION si aún no llegó una versión. |
| Clasificación | mp_orders.py 83–119 y checkout.py 313–445 | Con identidad, importe, referencia, versión y transición compatibles, el pago queda PENDIENTE y el intento CHALLENGE_PENDIENTE. No se confirma la venta. |
| Lectura | native_routes.py 125–198 | La respuesta normal indica REVISION y no permite reintentar. La recuperación con el UUID original agrega estado_intento y operacion_incierta. Lee el estado local, sin refrescar la Order. |
| Perfiles históricos | profile_recovery.py 62–130 | La compatibilidad histórica requiere vínculo verificado. La recuperación supervisada consulta al proveedor y aplica el estado. No se ejecuta automáticamente al leer la recuperación móvil. |
| Capacidades | three_ds.py 14–16 y native_routes.py 218–219, 583–598 | MOBILE_VALIDATED=False determina NO_DISPONIBLE y el POST autenticado con parámetros válidos responde 503 antes de consultar al proveedor. |
| Presentación futura | native_routes.py 220–251 y three_ds.py 19–60 | Verifica usuario, UUID, cuota, intento, perfil, GET remoto y estado comercial. Si ya no hay desafío devuelve 204. Si procede, entrega HTML protegido con iframe y vencimiento. |

La [guía oficial de 3DS para Orders](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/payment-management/integrate-3ds) sitúa la URL en `transactions.payments[i].payment_method.transaction_security.url`. El modelo resumido no la expone. El servidor la lee del JSON original de un GET verificado al abrir el desafío. Exige una única transacción compatible, importes sin acreditar, sin reembolsos ni contracargos, HTTPS y origen y ruta mexicanos permitidos. Faltan datos para afirmar que la orden real satisface esas condiciones. La vigencia local es el mínimo entre ambos vencimientos comerciales y 40 minutos desde la fecha más temprana de creación local o remota. Puede cerrar antes que el plazo del proveedor.

## Contrato y cliente

OpenAPI 3.6.5 diferencia NativePayment de RecoveredPayment. Solo el segundo incluye estado_intento y operacion_incierta. El POST 3ds no recibe un resultado del cliente. El 200 es text/html, el 204 no tiene cuerpo y los errores documentados son JSON. El contrato [Flutter V3.2.5](FLUTTER_V3.2.5_BACKEND_V3.6.5.md) exige conservar el UUID, consultar y evitar otro cobro.

Se revisó en modo de lectura una copia local con pubspec.yaml 3.2.5+14 dentro de una carpeta rotulada V3.1.0, sin metadatos Git. No se ha comprobado su correspondencia binaria con el dispositivo.

- `lib/features/payments/domain/entities/saved_card.dart:378–393,444–489` interpreta la capacidad y recupera estado_intento.
- `lib/features/payments/data/financial_coordinator.dart:282–326` repite consultas automáticas para CONSULTAR. REVISION con desafío no entra en ese bucle ni califica como éxito o reintento. Devuelve PaymentOutcome.review.
- `lib/features/payments/presentation/screens/purchase_screen.dart:244–259,505–516` traduce el resultado a unconfirmed y muestra «Pago sin confirmar». El texto también puede aparecer por otras causas.
- `lib/features/checkout/presentation/screens/checkout_screen.dart:288` y `financial_coordinator.dart:91` bloquean el flujo nativo si isThreeDsAvailable es verdadero. No se encontró una ruta móvil al POST 3ds ni presentación del desafío en el código revisado.

Se requiere un cambio móvil independiente. Distinguir verificación pendiente de fallo, conservar el diario y permitir consulta. Para una futura versión habilitada, reconocer solo la capacidad exacta 3DS_2_0, exigir reserva activa, solicitar el HTML mediante el cliente autenticado y cumplir el aislamiento Android documentado. Tras cierre, retorno o 204, consultar de nuevo. No considerar una navegación como autorización. Conservar el bloqueo para versiones sin soporte.

## Pruebas y evidencias

El diagnóstico anterior de instalación ausente se debió a permisos de aislamiento. El intérprete de .venv funcionó con Python 3.12.10 al autorizar su ejecución. También se detectó el runtime de Codex 3.12.14. No se instaló software ni se reemplazó el entorno. Si reaparece el error, comprobar primero la accesibilidad de la ruta base de pyvenv.cfg en el contexto autorizado. Si realmente falta, preparar con autorización un entorno 3.12 paralelo usando los requisitos del repositorio, sin sobrescribir el anterior.

Se ejecutó pytest sobre una copia temporal de los archivos versionados del backend y el nuevo test, sin .env ni credenciales heredadas de pagos. Se inicializó PostgreSQL 18.6 en loopback con puerto y clave efímeros, autenticación SCRAM y base reposteria_audit_test. Se activaron las pruebas PostgreSQL, conservando SQLite para los fixtures unitarios que lo usan. La instancia temporal se detuvo al finalizar.

| Ejecución | Resultado | Tiempo |
| --- | --- | --- |
| HMAC, perfiles, 3DS, capacidades, recuperación, Orders, Pro y concurrencia | 151 aprobadas | 68,94 s |
| Suite completa, incluye las focalizadas | 1972 aprobadas, sin fallos ni omisiones | 308,91 s |

Los dos archivos JSON de OpenAPI 3.6.5 tienen el mismo SHA-256 `aaceabaa37cbe91db14b1b68ff1558cdddb95e61369aa81c4d5a25dd6b79ab92`. Sin cambios de aplicación, móvil, despliegue o configuración externa. Solo se agregaron o ampliaron pruebas, este informe y la excepción específica de .gitignore para que Git muestre el informe.

- `tests/commercial/test_webhook_interoperability.py` añade cuatro vectores de éxito con digest fijo calculado externamente con .NET HMACSHA256 y datos sintéticos. Altera ID, request ID y timestamp dentro de ventana. Comprueba ambos sentidos del cruce de perfiles, cuerpo contradictorio, discriminación de mayúsculas y GET original. El proveedor simulado interrumpe con 503 después de autenticar para identificar esa frontera. Los casos rechazados no llegan al GET. Los vectores no acreditan el secreto real.
- `tests/administracion/test_profile_recovery.py` amplía la recuperación histórica sobre PostgreSQL. Verifica el estado específico, la reserva activa, ausencia de reintento, respuesta ordinaria sin estado_intento y conteos estables de ventas y movimientos tras recuperación repetida, doble notificación y conciliación. Mantiene el control de un ticket y stock final.
- `tests/test_365_challenge.py` cubre HTML, origen, expiración, importe pagado, transacción, datos faltantes y errores sanitizados. La simulación de capacidad habilitada en test_profile_recovery se limita al proceso de prueba. No valida WebView, cookies, red bancaria ni APK.
- `tests/test_native_capabilities.py` compara el esquema generado con los dos JSON publicados y verifica los tipos de respuesta. `tests/integration/test_commerce_concurrency.py` ejercita condiciones de carrera y efectos comerciales.

## Validación posterior en Staging, sujeta a autorización

1. Confirmar revisión activa, ambiente test, identidad de vendedor y aplicación, restricciones QA y separación de rutas. Mantener MOBILE_VALIDATED=False. Registrar solo resultados de comprobación sin datos sensibles.
2. Consultar primero la intención existente con su UUID original y comprobar la situación actual de la Order mediante un canal autorizado. No reenviar tarjeta, token, alta ni creación de pago. Si la reserva venció o hay discrepancias, detener el flujo comercial y revisar.
3. Tras verificar la configuración, solicitar una entrega auténtica de prueba con firma vigente. Exigir categoría valid y respuesta 200 para una orden compatible. Diferenciar el éxito HMAC del procesamiento posterior. Comprobar duplicados con entregas auténticas del mismo evento, sin capturar ni reproducir firmas.
4. Comparar por pedido los conteos de venta, pago, ticket, movimientos y stock antes y después. Un desafío pendiente no debe acreditar ni emitir ticket. Una aprobación aplicable debe producir una única confirmación y ticket sin descontar otra vez la reserva. Revisar eventos antiguos y repetidos.
5. Con la versión actual verificar NO_DISPONIBLE, recuperación pendiente y ausencia de segundo cobro. Para presentar 3DS se requiere una fase posterior autorizada con cliente compatible, laboratorio QA restringido y pruebas Android de éxito, fallo, retorno, expiración, pérdida de red, aislamiento de sesión y CSP. No abrir acceso global. Detenerse ante discrepancias de identidad, firma, reserva o efectos comerciales.
