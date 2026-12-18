# DulceGestión Mobile — Checkout y notificaciones

## Resumen ejecutivo

El carrito muestra un subtotal estimado y una acción persistente. El checkout reúne productos, entrega, pago y cotización en una vista. La confirmación usa el importe del servidor y mantiene la idempotencia existente. Las notificaciones flotantes aparecen debajo del contenido, con acciones como Ver carrito y Deshacer.

La selección de domicilios permite reutilizar una dirección, introducirla manualmente o pedir la ubicación al sistema. El mapa integrado y la conciliación de Checkout Pro tienen dependencias pendientes. La app se mantiene en SPEI y pago en efectivo al recibir cuando la entrega y el servidor lo permiten.

## Auditoría y respaldo

- Línea base de 34 pruebas aprobadas. Se revisaron GoRouter, Riverpod, repositorios Dio, modelos de catálogo y existencias, favoritos locales, carrito por cuenta, entrega, cotización, confirmación, pedidos y temas Inter.
- El respaldo anterior a la edición está en `.dg-mobile-recovery/premium-checkout/original/`. Los registros de continuidad están junto al respaldo.
- Esta copia del proyecto carece de metadatos de Git. Se inventariaron los cambios comparándolos con el respaldo local.
- Skills verificadas y aplicadas al alcance móvil: Flutter Engineering, Frontend Design, Performance Optimization, Automated Testing, Payment Integration y Backend Security. Los métodos de pruebas se aplicaron mediante Flutter Test. Las skills `dart-engineering`, `mobile-app-design`, `mobile-ux-design`, `accessibility` y `frontend-testing-debugging` no estaban instaladas.

## Arquitectura y pantallas

| Área | Implementación |
| --- | --- |
| Carrito | Lista lazy, cantidades, eliminación con Deshacer, subtotal de referencia, fotos reales cuando el catálogo las aporta, placeholder y validación del stock conocido. El usuario puede reducir cantidades si cambia el inventario. La cotización confirma importes y disponibilidad. |
| Checkout | Resumen con miniatura y detalle desplegable, selector de entrega, cambio de sucursal o domicilio, métodos en una hoja inferior, reintento de cotización y total junto a Confirmar pedido. Una respuesta anterior pierde vigencia al cambiar selección o contenido. |
| Retiro | Selección de sucursales reales. Los horarios y el estado abierto/cerrado en tiempo real no aparecen en el modelo utilizado. La disponibilidad definitiva depende de la cotización. |
| Domicilios | Acceso al formulario desde direcciones guardadas. Guardar una dirección desde checkout la selecciona de inmediato. El formulario valida los campos y conserva el punto al editar. La entrada manual acepta coordenadas copiadas de otra aplicación de mapas. |
| Notificaciones | Un `ScaffoldMessenger` coordina el snackbar flotante con los elementos inferiores y el teclado. Deduplica avisos simultáneos, conserva los errores hasta que se cierran, y usa dos segundos para confirmaciones simples. |
| Productos y favoritos | Tarjetas compactas, foto flexible y precio junto al botón. El botón muestra un check tras guardar, el contador conserva su animación y el corazón refleja el estado al instante. La confirmación de favoritos ocurre en el control. Un fallo al guardar genera un aviso. |
| Inicio y confirmación | El banner calcula su altura con el texto y conserva su llamada a la acción. La confirmación de pedido conserva el check animado y ahora permite desplazarse con texto grande. |
| Localización | Se mantienen Inter, los temas existentes y es-MX. Las acciones nuevas principales y el plural de productos utilizan ARB generados. Persiste texto heredado fuera de ARB. |

## FastAPI, pagos y seguridad

La referencia disponible es el OpenAPI **3.4.0** descargado previamente del endpoint público de Render. En esta revisión la consulta de actualización agotó el tiempo de espera. [OpenAPI público de FastAPI](https://cadena-reposteria.onrender.com/openapi.json)

- `GET /movil/sucursales/{bid}/catalogo` exige Bearer y devuelve stock por sucursal. El cliente actual consume un máximo de 100 productos por solicitud. Una ausencia en ese bloque no es evidencia de eliminación del catálogo.
- `POST /movil/cotizaciones` calcula subtotal, descuento, envío y total mediante datos de entrega e inventario. Para confirmar, `POST /movil/checkout` recibe `cotizacion_id`; se conserva el encabezado de idempotencia del cliente.
- `POST /movil/pedidos/{oid}/checkout-pro` exige Bearer, `oid` positivo e `Idempotency-Key` de 8–100 caracteres. El GET correspondiente acepta `pago_id` opcional. La respuesta define `pago_id`, `estado`, `estado_checkout`, `checkout_url` y `vence`. El 503 puede indicar proveedor desactivado o conciliación pendiente. El esquema no enumera las transiciones ni acredita por sí solo que sea seguro reintentar.
- SPEI conserva el registro de referencia y verificación posterior. La app no captura tarjetas ni interpreta parámetros de retorno como aprobación.
- La prueba de idempotencia cubre la reutilización de la clave para la misma cotización. La recuperación del pedido después de cerrar la app durante una confirmación ambigua sigue pendiente de validación de extremo a extremo.
- El prototipo financiero conserva los tres puntos, los anillos con flechas, las ondas de resultado y el check o cruz progresivos. Para integrarlo se requiere aprobación visual y probar recuperación por cuenta, URLs autorizadas, expiración, reintentos, conciliación y propiedad del pedido.
- Los permisos de ubicación son de uso en primer plano. Los datos de ubicación sirven para el domicilio y se envían al backend al guardar. Se conserva TLS, el almacenamiento seguro de sesión y la separación por cuenta del carrito. La cobertura de autorización en servidor requiere un entorno de prueba verificado.

## Ubicación y mapas

El canal Flutter usa `LocationManager` en Android y `CoreLocation` en iOS. Solicita permiso nativo desde una acción expresa, ofrece ajustes ante bloqueo y trata separadamente la ubicación aproximada, pérdida de señal y espera agotada. Cancela la lectura al salir del formulario y al pasar al fondo durante una lectura. Se puede volver de ajustes y pedir la ubicación otra vez.

FastAPI exige calle, exterior, CP y coordenadas en `Address`. Una dirección manual sigue necesitando un punto válido. La app no geocodifica una dirección a partir de texto. OpenFreeMap admite uso comercial gratuito y ofrece cartografía derivada de OpenStreetMap, con atribución requerida y sin SLA. No hay proveedor de mapas y geocodificación configurado en el proyecto. Integrar un motor de mapas y validar búsqueda, geocodificación inversa, licencia, atribución y caché queda pendiente de autorización de descargas. [OpenFreeMap](https://openfreemap.org/) · [Política de teselas públicas de OSM](https://operations.osmfoundation.org/policies/tiles/)

## Rendimiento y verificación

Se conservaron caché de imágenes, decodificación adaptada, listas lazy y variantes de movimiento reducido. Se redujo el contenido repetido y la pantalla actual ignora cotizaciones obsoletas. El rendimiento de 60, 90 y 120 Hz queda sin medir.

- `flutter doctor -v` confirmó Flutter 3.44.1, SDK Android 36.1.0 y JDK 21.0.10. El host carece de componentes de C++ para escritorio Windows.
- `flutter pub get --offline` resolvió desde caché. Cero dependencias añadidas.
- Formato verificado en 107 archivos Dart. El analizador reportó cero observaciones. Pasaron 50 pruebas y la prueba separada de capturas. Se ensayaron los ocho anchos solicitados en el carrito y una vista horizontal, alternando los dos temas con texto al 200 %. Los registros completos están en `.dg-mobile-recovery/premium-checkout/TEST-RESULTS.md`.
- El APK debug ARM64 se compila con Gradle offline. La compilación universal offline requiere artefactos Flutter de ARM de 32 bits y x86_64 ausentes de la caché.
- No había dispositivo Android ni un AVD configurado. Los permisos del sistema se ensayaron mediante el canal Flutter con fixtures. iOS requiere validación en macOS y dispositivo.

## Evidencias y archivos

[Capturas y descripción de los datos de prueba](evidence/premium-checkout/README.md). El inventario por ruta está en `.dg-mobile-recovery/premium-checkout/CHANGES.md`. Los registros, el código de capturas y las copias de respaldo se mantienen locales.

## Pendientes para producción

Validar permisos y precisión físicamente, ampliar la cobertura de checkout con datos autenticados de prueba, revisar infraestructura y política de mapas, validar horarios y elegibilidad por sucursal cuando exista el contrato, completar Checkout Pro tras aprobación visual y medir fluidez en Android. No se realizaron cargos, escrituras en producción, cambios de infraestructura ni publicaciones. Coste **$0 MXN**.
