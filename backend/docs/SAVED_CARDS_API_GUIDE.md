> Para la candidata 3.6.3 consultar [la guía vigente](FINANCIAL_RECOVERY_CONTRACT_V3.6.3.md). El contenido anterior se conserva como referencia histórica.

# Cartera del cliente autenticado

| Método | Ruta | Resultado |
|---|---|---|
| GET | /movil/cartera/tarjetas | Referencias y metadatos de la cartera propia. |
| POST | /movil/cartera/tarjetas | Registro confirmado con consentimiento booleano true, token fresco e Idempotency-Key UUID. |
| PUT | /movil/cartera/tarjetas/{card_id}/predeterminada | Selección transaccional de tarjeta activa y vigente. |
| DELETE | /movil/cartera/tarjetas/{card_id} | 204 tras confirmación. Un segundo intento incierto consulta al proveedor antes de cerrar. |

Todas las rutas utilizan la sesión. Ninguna admite un identificador de cliente en la solicitud. La primera tarjeta queda sin selección predeterminada hasta una elección explícita. Al eliminar la predeterminada, el comprador puede elegir otra. Las tarjetas eliminadas se excluyen del listado. Una baja incierta inhabilita su uso.

El SDK utiliza tarjeta_sdk para tokenizar. La API recibe id como tarjeta_id para pago. La respuesta de inscripción comparte el esquema SavedCard del listado. Un 409 puede indicar alta o eliminación pendiente de conciliación. Un 503 también cubre la capacidad deshabilitada.

El listado cruza referencias locales con el listado del cliente en Customers/Cards. Verifica cliente externo, vendedor y ambiente. Las bajas inciertas siguen visibles como tales. La selección predeterminada es una preferencia comercial local. Los cuatro dígitos y el vencimiento son metadatos de la tarjeta verificada al inscribirla.
