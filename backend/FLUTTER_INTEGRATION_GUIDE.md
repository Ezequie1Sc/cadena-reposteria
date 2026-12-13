> Para la candidata 3.6.3 consultar [la guía vigente](docs/MOBILE_INTEGRATION_V3.6.3.md). El contenido anterior se conserva como referencia histórica.

# Flutter · recorrido del cliente

1. POST /auth/register registra únicamente clientes. Ejemplo: {"nombre":"Ana","apellido":"Luna","email":"cliente@example.org","password":"Frase privada local de ejemplo"}. POST /auth/login recibe email y password. Conserva el bearer en almacenamiento seguro del dispositivo. GET y PATCH /auth/me gestionan el perfil. POST /auth/cambiar-contrasena recibe password_actual y password; POST /auth/logout revoca la sesión.
2. Lista sucursales con GET /sucursales. GET /movil/sucursales/{id}/catalogo devuelve artículos activos asignados con stock positivo y precio. Flutter mantiene el carrito local con producto_id y cantidad.
3. Para domicilio, crea una dirección mediante POST /mis-domicilios. GET lista las propias, PUT /mis-domicilios/{id} reemplaza los datos y DELETE elimina la dirección guardada. Ejemplo:

```json
{"alias":"Casa","destinatario":"Cliente de prueba","telefono":"9999999999","calle":"Calle de prueba","exterior":"1","colonia":"Centro","municipio":"Calkiní","estado":"Campeche","codigo_postal":"24900","latitud":"20","longitud":"-90","predeterminada":true}
```

4. POST /movil/cotizaciones admite una de estas peticiones:

```json
{"modalidad":"RECOGIDA","sucursal_id":1,"metodo":"SPEI","productos":[{"producto_id":1,"cantidad":2}]}
```

```json
{"modalidad":"DOMICILIO","domicilio_id":1,"metodo":"CONTRA_ENTREGA","productos":[{"producto_id":1,"cantidad":2}]}
```

5. Presenta sucursal_id, conceptos, subtotal, descuento, envio, total, distancia_km y vence. La cotización no reserva inventario. Al aceptar, envía POST /movil/checkout con {"cotizacion_id":1} y el encabezado Idempotency-Key, por ejemplo movil-compra-0001. La respuesta 201 contiene {"pedido_id":1}. Ante 409 solicita otra cotización y muestra los importes antes de volver a confirmar. Ante desconexión repite exactamente el cuerpo y la clave original.
6. Para SPEI, registra el comprobante con POST /pagos, Idempotency-Key y {"pedido_id":1,"metodo":"SPEI","monto":"60.00","referencia":"Referencia bancaria real"}. Usa el total cotizado. El estado inicial es PENDIENTE. La verificación es manual por personal autorizado. Para contra entrega omite esta llamada: el repartidor registra el efectivo en la entrega.
7. GET /movil/pedidos?activos=true lista los activos; activos=false lista finalizados y cancelados. GET /movil/pedidos/{id} incluye estado_pago, modalidad, historial de fases con fecha y ticket_id cuando procede. Consulta GET /tickets/{ticket_id} o su variante /descargar. Para cancelar una reserva propia pendiente usa POST /mis-pedidos/{id}/cancelar. Los pedidos históricos anteriores a 3.1 siguen disponibles en /mis-pedidos.
8. Un 503 de enrutamiento permite ofrecer recogida. Para notificar cambios mientras la pantalla está visible, vuelve a consultar el pedido; el backend no publica GPS, ETA ni notificaciones push.

Los ejemplos usan identificadores ilustrativos. La especificación completa está en docs/openapi.json. La recuperación pública por correo requiere integrar un proveedor y un flujo de verificación antes de habilitar esa opción en Flutter.

## Cambios en 3.2

Una variación de stock conserva la cotización si todavía cubre las cantidades y las condiciones comerciales siguen iguales. Un cambio de precio, porte o domicilio exige nueva confirmación. El carrito no necesita recalcular existencias para decidir si procede el cobro. Mantén la misma clave en los reintentos de checkout. El listado paginado de seguimiento conserva el mismo JSON y carga los historiales de la página en conjunto.
