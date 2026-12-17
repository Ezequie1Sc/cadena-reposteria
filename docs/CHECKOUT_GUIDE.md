# Checkout móvil con FastAPI 3.4

El carrito muestra un subtotal estimado. Al elegir entrega y destino, la app solicita a FastAPI una cotización por cada método candidato. Solamente las cotizaciones vigentes que coinciden con la modalidad y el método seleccionado habilitan la compra. Cambiar el carrito o el destino invalida el resultado anterior.

| Método | Condición comercial | Acción del cliente |
| --- | --- | --- |
| Tarjeta de crédito o débito | FastAPI cotiza `MERCADO_PAGO` para el pedido | Continuar al pago, introducir los datos en el checkout alojado y volver a DulceGestión. |
| Transferencia SPEI | FastAPI cotiza `SPEI` y la compilación incluye las instrucciones autorizadas completas | Ver datos de transferencia, copiar los datos, transferir y registrar la referencia. El negocio verifica el abono. |
| Pago al recibir | La modalidad es `DOMICILIO` y FastAPI cotiza `CONTRA_ENTREGA` | Confirmar el pedido y pagar en efectivo al recibirlo. |

## Registro y recuperación

1. Antes de confirmar, Flutter guarda la cotización y las claves de pedido y de pago en el almacenamiento seguro de la cuenta y del servidor.
2. `POST /movil/checkout` recibe la cotización y su clave de idempotencia. El servidor comprueba precios, inventario, destino y vigencia. Flutter guarda el identificador devuelto y consulta el seguimiento autenticado.
3. Para tarjeta, Flutter consulta primero el intento existente. Para iniciar un intento se requiere una acción del cliente, un pedido compatible sin pago y una respuesta de intento inexistente. El POST de Checkout Pro utiliza su propia clave.
4. Antes de abrir el navegador, Flutter guarda el identificador del pago. Solo abre un enlace HTTPS permitido del checkout que FastAPI devuelve para un intento pendiente y vigente.
5. Al regresar del navegador o recuperar la sesión, Flutter consulta el pedido y el intento. Durante una comprobación de un pago pendiente puede volver a consultar dos veces, a los tres y ocho segundos. El cliente también puede consultar manualmente. Volver del navegador nunca modifica el estado financiero.
6. Una confirmación de pedido interrumpida se reanuda con la misma cotización y clave. Una respuesta ambigua conserva la referencia. El seguimiento y la cancelación utilizan los endpoints existentes de cliente.

## Configuración SPEI

La compilación admite `SPEI_BANK`, `SPEI_BENEFICIARY`, `SPEI_CLABE` y `SPEI_CONCEPT` mediante `--dart-define`. Son datos públicos de la cuenta recaudadora. El concepto admite la sustitución de `{pedido}`. La app comprueba longitud y dígito verificador de la CLABE. El negocio debe confirmar la titularidad, la vigencia y el concepto. Los valores predeterminados están vacíos.

La pantalla obtiene el importe del pedido autenticado. `POST /pagos` registra una referencia bajo una clave vinculada a servidor, cuenta y pedido. Una revisión bancaria pendiente se consulta en el detalle del pedido. Un futuro endpoint autenticado por sucursal o pedido permitiría actualizar las instrucciones sin distribuir una compilación nueva.

[Informe de implementación y validación V3](COMMERCIAL_FLOW_V3_REPORT.md)

