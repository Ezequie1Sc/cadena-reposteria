# DulceGestión Backend 3.6.4 · Disponibilidad de pagos móviles

Base local 3.6.3 en main, d1b06ea. Hotfix pendiente de publicación y despliegue. No requiere migrar, cambiar dependencias ni alterar los contratos HTTP. La revisión sigue en d36000300001. El OpenAPI completo conserva 142 rutas y 183 operaciones.

## Qué cambia

La comprobación de método de pago exige ahora el argumento nombrado actor_id en cada llamada interna. En la cotización de domicilio se reutiliza el ID autenticado y revalidado tras calcular la ruta. La confirmación usa el ID del actor autenticado después de validar titularidad, vigencia y uso de la cotización. El cliente no puede proporcionar ese ID en el cuerpo. Se conserva el retorno idempotente de un pedido ya confirmado.

En el perfil con Checkout Pro apagado y pagos nativos restringidos, perder el ID hacía que la lista QA denegara la operación aun para un usuario admitido. Antes del cambio las dos pruebas de recogida obtuvieron cotización y fallaron al confirmar con 409 y «Mercado Pago deshabilitado». La segunda comprobación de domicilio también perdía el ID antes de seleccionar la oferta. Cinco de los ocho casos nuevos fallaron antes de la corrección.

La cotización inicial de recogida ya pasaba el ID en 3.6.3. En Flutter 3.2.4+13 el aviso de ausencia de métodos aparece cuando no se obtiene ninguna oferta y se filtran los mensajes de método deshabilitado o no disponible. SPEI se solicita solo si hay instrucciones válidas y contra entrega solo en domicilio. El fallo reproducido al confirmar no basta para explicar un aviso anterior a la confirmación.

## Staging observado antes de desplegar este hotfix

Consultas de diagnóstico de solo lectura. Ambas sucursales activas, con 15 productos activos asignados y stock positivo por sucursal. Hecelchakán tiene 50 unidades por producto y Calkiní 30. Mercado Pago, SPEI y efectivo figuran activos en el catálogo global. Se encontraron cotizaciones históricas de recogida con Mercado Pago para ambas sucursales. No se hicieron nuevas cotizaciones ni pedidos remotos.

Las dos sucursales carecen de latitud, longitud y fila de configuración de reparto. Sin política la selección de domicilio las excluye antes de calcular distancias. Se requiere configuración comercial autorizada con coordenadas verificadas, horarios, tarifas, cobertura y condiciones de contra entrega. Verificar también OSRM_BASE_URL, ausente en el archivo principal de Staging. No se habilitaron valores por defecto.

Los dos archivos de configuración de Staging coinciden en la restricción QA y los dos clientes autorizados. Ambos obtuvieron HTTP 200 en capacidades y contexto, con pagos nativos y tarjetas habilitados, Visa y Mastercard, Checkout Pro apagado. La cuenta administrativa recibió 403 en ambos endpoints. No se inspeccionó directamente la variable del proceso Render. El rechazo por rol administrativo no prueba exclusión de otros clientes.

## Validación

La regresión en tests/commercial/test_mobile_qa.py cubre ambas sucursales, domicilio con y sin política, reintento idempotente sin segundo descuento, usuarios no autorizados y retirada de acceso antes de confirmar. Se mantienen las reglas financieras de REC-01, las verificaciones de sesión y la validación global del método de pago.

En PostgreSQL local 18.6 aislado se habilitaron las integraciones con RUN_POSTGRES_INTEGRATION_TESTS=1. Las pruebas funcionales históricas también usan SQLite. Pasaron 106/106 casos focalizados en 36.65 s. La única ejecución completa terminó con 1,930/1,930 en 327.66 s, cero errores, fallos u omisiones. Ver [JUnit focalizado](TEST_REPORT_V3.6.4-targeted-junit.xml) y [JUnit completo](TEST_REPORT_V3.6.4-junit.xml).

## Dictamen

GO local para el hotfix. El aviso físico se produjo antes de confirmar. En checkout_screen.dart de Flutter 3.2.4+13, «Sin métodos habilitados» y «Pago no disponible» dependen de _commercialBlock, activado cuando todas las cotizaciones candidatas quedan sin oferta y sin otro error. No se dispone de la respuesta original ni se ha demostrado qué condición de la configuración o del usuario provocó el rechazo de Mercado Pago en ese momento.

Para cerrar el incidente, capturar en la siguiente validación autorizada de Staging el método, la sucursal, el código HTTP y detail redactado de POST /movil/cotizaciones con la cuenta QA del dispositivo. Verificar el despliegue y la lista efectiva del servicio en ese instante. Confirmar que la oferta se muestra antes de probar el checkout. Domicilio continúa bloqueado por configuración. No se valida ningún cobro ni se autoriza Production.
