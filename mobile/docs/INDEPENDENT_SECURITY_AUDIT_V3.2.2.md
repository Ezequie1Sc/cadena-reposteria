# Auditoría independiente — DulceGestión Mobile V3.2.2+11

**Fecha:** 12 de diciembre de 2026  
**Resultado general:** **NO-GO** para instalación QA, homologación Sandbox y recuperación financiera. **NO-GO** para pagos nativos reales en Production.  
**Modo:** inspección de solo lectura. No se modificó código de la app o backend, pruebas existentes, configuraciones o APK; no se instalaron APK, no se realizaron transacciones, no se accedió a credenciales privadas y no se inicializó Git. El único archivo generado es este informe.

## 1. Resumen ejecutivo

La suite solicitada se ejecutó secuencialmente: `flutter analyze --no-pub` terminó sin incidencias y `flutter test --no-pub` pasó **162/162** pruebas. Esto valida el análisis Dart y el comportamiento cubierto, pero no demuestra la integración del journal ni los flujos Android financieros reales.

Los hallazgos que impiden aprobar la entrega son:

1. Los product flavors nativos no están vinculados ni comparados con `APP_ENV`/`API_BASE_URL` antes de construir el cliente HTTP. Los valores Dart por defecto son Production; `BuildConfig` se expone por un método nativo que Dart no consume. Staging puede compilar como paquete Staging y conectarse a Production, y el control de Google Sign-In depende del mismo `APP_ENV` no verificado.
2. El selector muestra pago con tarjeta nueva y guardada, pero el flujo de compra persiste solamente el método `MERCADO_PAGO`; `PurchaseScreen` continúa por Checkout Pro. No se encontró ninguna invocación a `payWithCard`. El `AddCardScreen` de la ruta de cartera captura un token y lo descarta.
3. `FinancialRecoveryJournal` está implementado como clase, pero no tiene consumidores. El alta desde el selector publica directamente con una UUID nueva y no consulta recuperación. Por tanto, ni el registro previo al POST ni la recuperación de operaciones inciertas están activos.
4. Los APK existentes son exclusivamente **debug**, `debuggable=true` y firmados con certificado Android Debug. No se encontró ningún APK release; el ZIP no contiene APK.
5. La documentación de certificación declara GO para QA y Sandbox pese a los puntos anteriores.

No se observó evidencia de que PAN o CVV atraviesen el `MethodChannel` del flujo nativo PCI ni de que el token se persista. **Sí** se transporta temporalmente el token por `Intent` y `MethodChannel` hacia Dart, y se incluye en el POST al backend. Ese tránsito efímero es necesario para completar el pago/alta; el token es sensible y debe seguir siendo transitorio, no persistirse ni registrarse. Esto no constituye una afirmación de cumplimiento PCI DSS ni de certificación 3DS.

## 2. Alcance, método y limitaciones

- Se compararon los archivos persistentes del proyecto actual y el backup `C:\Users\EZEQUIEL SALAZAR\Downloads\DulceGestion-Mobile-V3.2.1-Backup-20261212-122908` por rutas y SHA-256, excluyendo salidas generadas (`build`, `.dart_tool`, `.gradle`). El árbol no contiene `.git`; por ello, esta comparación no acredita autoría, commits ni procedencia de compilación.
- El backend `C:\Users\EZEQUIEL SALAZAR\Downloads\DulceGestion-Backend-v3.2\backend` se inspeccionó en modo lectura. No se ejecutó su suite ni se contactaron servicios externos.
- Los APK se analizaron sin instalarlos mediante `apkanalyzer` y `apksigner`; no se reconstruyeron.
- El ZIP se verificó recorriendo y descomprimiendo todas sus entradas. Se revisaron nombres de archivos sensibles y se ejecutó una búsqueda acotada de patrones de alta confianza, sin mostrar posibles valores. Esto no equivale a una certificación exhaustiva de secretos ni a un análisis dinámico.
- No se dispuso de una traza reproducible de los argumentos exactos de compilación (`--dart-define`) usados para generar los APK. Por ello, no se atribuye a los binarios un `APP_ENV` concreto si el código fuente no permite confirmarlo.

## 3. Comparación con V3.2.1

Comparación del árbol de archivos, sin artefactos generados:

### Creados

- `docs\MERCADO_PAGO_SANDBOX_TEST_PLAN.md`
- `docs\MOBILE_V3.2.2_RELEASE_NOTES.md`
- `docs\RELEASE_CERTIFICATION_V3.2.2.md`
- `lib\features\payments\data\financial_recovery_journal.dart`
- `lib\shared\widgets\feedback\staging_environment_banner.dart`
- `test\unit\v322_environment_and_recovery_test.dart`

### Modificados

- `android\app\build.gradle.kts`
- `android\app\src\main\AndroidManifest.xml`
- `android\app\src\main\kotlin\com\dulcegestion\mobile\NativePaymentChannelHandler.kt`
- `android\local.properties` (configuración local de build)
- `lib\core\config\app_config.dart`
- `lib\core\network\api_endpoints.dart`
- `lib\features\payments\data\repositories\native_payment_repository.dart`
- `lib\features\payments\domain\entities\saved_card.dart`
- `lib\features\payments\domain\services\payment_gateway_adapter.dart`
- `lib\features\payments\presentation\widgets\checkout_payment_selector_sheet.dart`
- `lib\features\settings\presentation\screens\settings_screen.dart`
- `pubspec.yaml`
- `test\widgets\v320_wallet_and_card_experience_test.dart`
- `test\widgets\v321_checkout_wallet_selector_test.dart`

### Eliminados

**Ningún archivo persistente de código o prueba eliminado.**

Los dos archivos de pruebas preexistentes modificados solo agregan implementaciones de los nuevos métodos de recuperación a sus adaptadores falsos; la comparación no encontró eliminación ni debilitamiento de assertions. El archivo nuevo contiene seis pruebas declaradas. La ejecución actual confirmó el total efectivo de 162, frente a las 156 pruebas originales reportadas.

## 4. Hallazgos

### ENV-01 — El flavor Android no gobierna la configuración Dart ni bloquea tráfico inconsistente

- **Severidad:** ALTA
- **Archivo y líneas:** [app_config.dart](../lib/core/config/app_config.dart#L26), líneas 26–33 y 64–153; [dio_client.dart](../lib/core/network/dio_client.dart#L16), líneas 16–20; [build.gradle.kts](../android/app/build.gradle.kts#L44), líneas 44–56; [NativePaymentChannelHandler.kt](../android/app/src/main/kotlin/com/dulcegestion/mobile/NativePaymentChannelHandler.kt#L85), líneas 85–93; [external_auth_contract.dart](../lib/features/auth/domain/services/external_auth_contract.dart#L79), líneas 79–95.
- **Evidencia verificable:** `APP_ENV` tiene default `production` y `API_BASE_URL` default al host de Production. `DioClient` usa `AppConfig.apiBaseUrl` directamente. `validateEnvironment` existe, pero una búsqueda global encontró únicamente su definición, no una llamada de bootstrap, provider ni cliente HTTP. Los flavors sí declaran `BuildConfig.FLAVOR_ENV` y `AUTHORIZED_API_URL`; `getEnvironmentInfo` los devuelve, pero no hay consumidor Dart de ese método. `supportsGoogleSignIn` se decide por `APP_ENV`, no por el flavor nativo. `GOOGLE_WEB_CLIENT_ID` tiene default vacío.
- **Impacto:** un build `--flavor staging` sin `--dart-define=APP_ENV=staging` y `API_BASE_URL` de staging conservará los defaults de Production. Aun con defines, un par incoherente no se bloquea porque la validación no se ejecuta. Esto puede enviar una sesión/operación desde la app QA al backend Production y ocultar el banner Staging; también deja Google Sign-In habilitado por configuración Dart si `APP_ENV` queda en Production. No afirmo que el APK entregado haya usado esos argumentos: no existe evidencia del comando de build.
- **Escenario de reproducción:** compilar Staging sin `--dart-define`; iniciar la app y observar `DioClient.baseUrl`, el valor mostrado en Settings y el resultado de `supportsGoogleSignIn`. Repetir con `APP_ENV=staging` y `API_BASE_URL` de Production: el proceso tampoco falla antes de red.
- **Solución propuesta:** derivar configuración Dart desde una fuente ligada al flavor nativo o inyectar defines por variante de forma obligatoria; validar app ID, flavor, ambiente, scheme y host durante bootstrap y abortar antes de construir/habilitar cualquier cliente de red; aplicar el mismo guard nativo a OAuth Staging. No usar Production como fallback de Staging.
- **Pruebas necesarias:** build tests para ambos flavors con defines ausentes, correctos e inconsistentes; aserción de que el caso inconsistente no emite solicitud alguna; prueba de que el canal Google Sign-In rechaza Staging incluso ante invocación directa.

### PAY-01 — El selector de tarjeta nativa no llega a un POST de pago; la ruta Add Card descarta el token

- **Severidad:** ALTA
- **Archivo y líneas:** [checkout_payment_selector_sheet.dart](../lib/features/payments/presentation/widgets/checkout_payment_selector_sheet.dart#L91), líneas 91–108 y 230–390; [checkout_screen.dart](../lib/features/checkout/presentation/screens/checkout_screen.dart#L215), líneas 215–246 y 287–305; [purchase_screen.dart](../lib/features/payments/presentation/screens/purchase_screen.dart#L232), líneas 232–276; [add_card_screen.dart](../lib/features/payments/presentation/screens/add_card_screen.dart#L100), líneas 100–140; [app_router.dart](../lib/app/router/app_router.dart#L208), líneas 208–214; [native_payment_repository.dart](../lib/features/payments/data/repositories/native_payment_repository.dart#L104), líneas 104–130.
- **Evidencia verificable:** el selector registra una tarjeta nueva, pero “pagar con tarjeta nueva” y tarjeta guardada solo retornan un `CheckoutPaymentSelection`. `CheckoutScreen` retiene `_cardMode`/tarjeta elegida, pero al crear la compra guarda `quotation.paymentMethod`; no pasa modo ni tarjeta al flujo de compra. `PurchaseScreen` llama `checkout.checkoutPro(...)` para `MERCADO_PAGO`. `payWithCard` aparece en la interfaz y el adaptador, pero una búsqueda en `lib` no encontró un callsite. Por separado, la ruta de `AddCardScreen` no pasa `onSubmitValidated`; `_submit` lanza captura segura, pero no llama `saveTokenizedCard` ni `payWithCard` con el token devuelto.
- **Impacto:** seleccionar tarjeta guardada o nueva no inicia pago nativo; la compra sigue por Checkout Pro. Agregar tarjeta desde la pantalla de cartera aparenta procesar captura, pero no registra la tarjeta. El flujo nativo financiero anunciado no está completo.
- **Escenario de reproducción:** desde Checkout, seleccionar “tarjeta nueva” o una tarjeta guardada, confirmar método y continuar. Verificar que se usa el flujo de Checkout Pro y no `POST /movil/pedidos/{id}/pagos-nativos`. Desde Cartera, abrir “Agregar tarjeta”, completar captura y observar que no se envía el POST de alta ni se refresca la cartera.
- **Solución propuesta:** conectar explícitamente la selección con la ejecución posterior al pedido: captura/tarjeta guardada → token de un solo uso → POST nativo → estado/recovery; mantener Checkout Pro como una opción separada. Hacer que la ruta de cartera complete el alta y maneje su estado terminal o elimine el formulario muerto.
- **Pruebas necesarias:** pruebas de widget y repositorio que demuestren POST nativo para tarjeta nueva y guardada, selección de Checkout Pro sin POST nativo, registro desde Cartera, y conciliación de pago aprobado/pedido/reserva.

### REC-01 — El journal y los endpoints de recuperación no participan en operaciones financieras

- **Severidad:** ALTA
- **Archivo y líneas:** [financial_recovery_journal.dart](../lib/features/payments/data/financial_recovery_journal.dart#L122), líneas 122–239; [checkout_payment_selector_sheet.dart](../lib/features/payments/presentation/widgets/checkout_payment_selector_sheet.dart#L91), líneas 91–108; [native_payment_repository.dart](../lib/features/payments/data/repositories/native_payment_repository.dart#L48), líneas 48–61 y 104–190.
- **Evidencia verificable:** búsqueda de `FinancialRecoveryJournal(` encuentra únicamente su constructor/definición en el propio archivo. `recordBeforePost` no tiene consumidor. `saveTokenizedCard` se llama directamente y recibe `const Uuid().v4()` nuevo para cada intento; no se persiste antes del POST. `recoverNativePayment` y `recoverCardEnrollment` tienen métodos y endpoints, pero no callers en `lib`. El pago nativo tampoco tiene caller. El formulario Add Card descarta el token.
- **Impacto:** el registro de tarjetas no tiene protección local durable ante caída después de que backend/proveedor aceptó el POST. Si el usuario reintenta, la app genera otra UUID y otro token, y puede crear una segunda alta. No hay recuperación después de reinicio/cierre de sesión. El guardado del journal que sí existe no prueba que una solicitud real espere su confirmación. **No se observó un reintento automático de POST nativo;** el riesgo activo en altas es el reintento manual sin recuperación y con clave nueva.
- **Escenario de reproducción:** simular que `POST /movil/cartera/tarjetas` alcanza al backend pero se pierde la respuesta. La UI presenta error genérico; volver a intentar genera otra UUID. Tras reinicio no existe código que lea una entrada o consulte recuperación.
- **Solución propuesta:** antes de cada POST mutable, crear y esperar persistencia de una entrada con cuenta/ambiente/URL/UUID/operación; ante timeout, 404 ambiguo, 503 o respuesta inválida, conservarla y consultar el endpoint correspondiente antes de ofrecer otra operación. Solo generar nuevo token y nueva UUID cuando una respuesta terminal del backend autorice expresamente el retry; cerrar la entrada solo con confirmación terminal.
- **Pruebas necesarias:** integración POST+journal con verificación del orden; error de almacenamiento que impide el POST; reinicio y nuevo provider; cambio de cuenta/ambiente y logout/login; éxito remoto con respuesta perdida; 404, 409, 503 y timeout; doble pulsación; alta/pago aprobado con estado local pendiente; no segundo POST mientras no exista autorización backend.

### JRN-01 — Datos dañados y lecturas fallidas se convierten silenciosamente en “sin operaciones”; serialización solo por instancia

- **Severidad:** MEDIA
- **Archivo y líneas:** [financial_recovery_journal.dart](../lib/features/payments/data/financial_recovery_journal.dart#L13), líneas 13–33 y 99–113; líneas 136–168 y 173–239.
- **Evidencia verificable:** `listAll` y `_readRawUnlocked` capturan cualquier error de lectura/JSON y devuelven lista vacía. Luego `recordBeforePost` puede escribir sobre la lista vacía, sustituyendo el contenido dañado que podría incluir una operación incierta. `_queue` serializa solamente operaciones de una instancia; dos instancias que lean-modifiquen-escriban la misma clave pueden perder una actualización. `fromWire` clasifica cualquier tipo desconocido como `nativePayment`; no se rechaza una versión de schema desconocida. `findPendingForOrder` no filtra por estado.
- **Impacto:** si el journal se conecta sin endurecer, una operación pendiente puede desaparecer de la vista de recuperación o ser sobrescrita; la concurrencia puede perder una de dos entradas. Una entrada corrupta puede ocultar todas las demás. El problema es latente porque actualmente el journal no se usa.
- **Escenario de reproducción:** inyectar JSON truncado o falla de lectura; llamar `listAll` y después `recordBeforePost`. Para concurrencia, crear dos journals con la misma cuenta/clave de almacenamiento y ejecutar dos `recordBeforePost` simultáneos.
- **Solución propuesta:** no transformar errores de lectura en estado vacío; conservar y reportar el error con una ruta de cuarentena/recuperación que no borre datos; validar schema, ambiente, URL, cuenta, operación y UUID; serializar mediante un único coordinador compartido/operación transaccional y filtrar por estados abiertos.
- **Pruebas necesarias:** JSON truncado, elemento inválido junto a entradas válidas, schema futura, error de lectura, escritura tras corrupción, dos instancias concurrentes y cierre de entrada solo para estado terminal confirmado.

### FIN-01 — Una respuesta “APROBADO + FINALIZAR” se considera éxito aunque pedido/reserva no estén confirmados

- **Severidad:** MEDIA
- **Archivo y líneas:** [saved_card.dart](../lib/features/payments/domain/entities/saved_card.dart#L234), líneas 234–243 y 450–456; backend [native_routes.py](<../../../../DulceGestion-Backend-v3.2/backend/app/modules/payments/native_routes.py#L118>), líneas 118–148.
- **Evidencia verificable:** ambos getters `isCommerciallyConfirmed` exigen pago `APROBADO` y acción `FINALIZAR`, pero solo excluyen pedido `CANCELADO`/`EN_REVISION` y reserva `VENCIDA`. Admiten `estado_pedido=PENDIENTE`, reserva `ACTIVA`/desconocida y strings vacíos/desconocidos. El backend calcula la acción `FINALIZAR` para cualquier estado de pago distinto de `PENDIENTE`/`EN_PROCESO`; por ello la acción por sí sola no prueba que pedido y reserva se hayan aplicado.
- **Impacto:** si una respuesta inconsistente llega a un consumidor de estos getters, puede mostrar éxito comercial antes de que el pedido/reserva estén confirmados. Actualmente el flujo de pago nativo no está conectado, así que el impacto es latente; aun así, el contrato de dominio no falla de forma cerrada.
- **Escenario de reproducción:** parsear `accion=FINALIZAR`, `estado=APROBADO`, `estado_pedido=PENDIENTE`, `estado_reserva=ACTIVA`; el getter devuelve `true`. También probar campos desconocidos.
- **Solución propuesta:** requerir estados terminales explícitos esperados (`pedido=CONFIRMADO` y reserva `APLICADA`, según contrato), `FINALIZAR`, `APROBADO` y `operacion_incierta=false`; todo estado ausente/desconocido o discrepante debe derivar a revisión, nunca a éxito.
- **Pruebas necesarias:** pago aprobado con pedido pendiente, reserva activa/vencida/cerrada, acción `REVISION`/`CONSULTAR`, estado faltante/desconocido y respuesta `operacion_incierta=true`; repetir para pago y recuperación.

### AND-01 — La pantalla Flutter conserva PAN/CVV en controllers aunque el flujo los vuelve a pedir en PCI Fields

- **Severidad:** MEDIA
- **Archivo y líneas:** [add_card_screen.dart](../lib/features/payments/presentation/screens/add_card_screen.dart#L33), líneas 33–70, 79–100 y 127–140; [MercadoPagoCardCaptureActivity.kt](../android/app/src/main/kotlin/com/dulcegestion/mobile/MercadoPagoCardCaptureActivity.kt#L61), líneas 61–96 y 134–136; [NativePaymentChannelHandler.kt](../android/app/src/main/kotlin/com/dulcegestion/mobile/NativePaymentChannelHandler.kt#L112), líneas 112–123.
- **Evidencia verificable:** `AddCardScreen` contiene `TextEditingController` ordinarios y `TextFormField` para PAN/CVV; el submit valida esos datos, pero no los pasa al SDK: inicia una segunda captura en Activity. Los controllers se limpian al disponer la pantalla, pero PAN/CVV existen en memoria Dart durante la entrada. `setSecureScreen(true)` se invoca sin esperar y el bridge captura/silencia errores. En contraste, la Activity nativa usa `PCIFieldState`, aplica `FLAG_SECURE` y no devuelve PAN/CVV por el canal.
- **Impacto:** expone datos de tarjeta innecesariamente al estado Dart/UI y duplica la captura. No hay evidencia de persistencia ni transmisión de esos valores en este camino, pero no debe describirse todo el formulario como captura PCI del SDK. `FLAG_SECURE` reduce captura de pantalla cuando está activo, no convierte los TextFields en PCI Fields.
- **Escenario de reproducción:** abrir `/payments/add-card`, observar que el PAN/CVV se escriben en campos Flutter; tras validar, la Activity nativa vuelve a solicitar los datos. Simular fallo de `setSecureScreen` y comprobar que la UI no informa de la falta de protección.
- **Solución propuesta:** eliminar los campos de PAN/CVV Flutter y capturar únicamente con los campos PCI del SDK; tratar como error explícito cualquier fallo al activar el modo seguro antes de mostrar campos sensibles.
- **Pruebas necesarias:** verificar que PAN/CVV no entran en estado Dart, logs, storage ni `MethodChannel`; que `FLAG_SECURE` está activo durante captura y que errores de activación impiden continuar.

### SDK-01 — La Activity devuelve marca `visa` fija para cualquier tarjeta

- **Severidad:** MEDIA
- **Archivo y líneas:** [MercadoPagoCardCaptureActivity.kt](../android/app/src/main/kotlin/com/dulcegestion/mobile/MercadoPagoCardCaptureActivity.kt#L295), líneas 295–305; [NativePaymentChannelHandler.kt](../android/app/src/main/kotlin/com/dulcegestion/mobile/NativePaymentChannelHandler.kt#L117), líneas 117–121.
- **Evidencia verificable:** al obtener `Result.Success`, se invoca `onTokenGenerated(tokenResult.data.token, "visa")` independientemente de los datos/metadatos del token.
- **Impacto:** cualquier integración que confíe en el campo devuelto identificaría Mastercard/Amex como Visa y enviaría `marca` equivocada. El pago nativo no tiene caller actualmente; por tanto, el defecto bloquea una futura integración y no demuestra un cargo erróneo ejecutado.
- **Escenario de reproducción:** tokenizar una tarjeta de prueba Mastercard/Amex y comparar marca retornada con la marca detectada por Mercado Pago.
- **Solución propuesta:** derivar la marca del resultado validado del SDK o del método de pago autorizado por capacidades; rechazar valores no soportados, sin fallback a Visa.
- **Pruebas necesarias:** parametrizar marcas admitidas/no admitidas y verificar el wire ID que llegaría al backend.

### ART-01 — No hay APK release; los únicos APK auditables son builds de depuración

- **Severidad:** ALTA
- **Archivo y líneas:** [build.gradle.kts](../android/app/build.gradle.kts#L35), líneas 35–39, 44–82; [AndroidManifest.xml](../android/app/src/main/AndroidManifest.xml#L22), líneas 22–49.
- **Evidencia verificable:** se encontraron tres APK de salida (debug genérico y flavors Production/Staging debug), cero APK con ruta/variante release y cero APK dentro del ZIP. Los dos APK flavor verificados son:
  - [app-production-debug.apk](../build/app/outputs/apk/production/debug/app-production-debug.apk): application ID `com.dulcegestion.mobile`; versionName `3.2.2`; versionCode `11`; `debuggable=true`; firma Android Debug, SHA-256 del certificado `1aecd825c4d7914481908eedcb5c5564495a23952b2c9b1a2a0de19bbe90ea22`; firma APK v2 verificada; SHA-256 del APK `5C6C156BE0F918BDCB1C1ECC0A5C0149961B6C502899572155515E145714C658`.
  - [app-staging-debug.apk](../build/app/outputs/apk/staging/debug/app-staging-debug.apk): application ID `com.dulcegestion.mobile.staging`; versionName `3.2.2`; versionCode `11`; `debuggable=true`; misma firma Android Debug; firma APK v2 verificada; SHA-256 del APK `6295D2A41DE37A6D43BFED74CC88377966796BE3F7A5FC6FC9CA15524135E370`.
- **Manifiesto/seguridad verificados:** `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `ACCESS_COARSE_LOCATION`, `ACCESS_FINE_LOCATION`, `AD_ID` y permiso generado de receiver. `MainActivity` exportada como launcher; `MercadoPagoCardCaptureActivity` no exportada. `allowBackup=false` y `usesCleartextTraffic=false` están presentes. La comprobación de aplicación/versiones coincide con lo reportado, pero solo para los APK debug existentes.
- **Impacto:** un APK debug no acredita configuración release, minificación, manifiesto release ni firma de distribución. No hay evidencia para verificar firma de Production ni para aceptar estos artefactos como APK QA de release.
- **Escenario de reproducción:** listar `build/app/outputs/apk`, verificar `debuggable=true`, validar con `apksigner`; no existe variante release para comparar.
- **Solución propuesta:** producir ambos APK release a partir de configuración reproducible y con certificado administrado de forma segura fuera del ZIP; entregar hashes y metadatos de build; no distribuir APK debug como paquete QA/Production.
- **Pruebas necesarias:** `apkanalyzer` y `apksigner` sobre APK release; application ID/version/manifest/activities/permissions; firma esperada; comparar `BuildConfig` y defines empaquetados; comprobar Staging aislado sin instalar en este paso de auditoría.

### DOC-01 — La certificación incluida declara GO no respaldados por la evidencia

- **Severidad:** ALTA
- **Archivo y líneas:** [RELEASE_CERTIFICATION_V3.2.2.md](RELEASE_CERTIFICATION_V3.2.2.md#L1), líneas 1–8; [MOBILE_V3.2.2_RELEASE_NOTES.md](MOBILE_V3.2.2_RELEASE_NOTES.md#L9), líneas 9–18.
- **Evidencia verificable:** la certificación declara GO para instalación QA, inicio de homologación y Checkout Pro. Las notas afirman validación de flavor/URL antes de red y persistencia antes de cada POST, pero la primera no tiene callsite y el journal no tiene consumidores. No existe release APK y el flujo de pago nativo no está conectado.
- **Impacto:** estos documentos pueden inducir una aprobación de QA/Sandbox con posibilidad de enrutamiento a Production, sin recuperación operativa y sin binario release comprobado.
- **Escenario de reproducción:** contrastar las justificaciones de GO con ENV-01, PAY-01, REC-01 y ART-01.
- **Solución propuesta:** retirar el GO hasta cerrar hallazgos altos y repetir pruebas; actualizar certificación con hashes de binarios efectivamente auditados, definiciones de ambiente y evidencia de escenarios reales Sandbox. No afirmar cumplimiento PCI DSS o certificación 3DS.
- **Pruebas necesarias:** revisión independiente posterior de configuración y evidencia de QA; comprobar que cada afirmación del release report corresponde a un test o artefacto verificable.

### ZIP-01 — El ZIP es íntegro, pero no es un paquete instalable y contiene configuración local

- **Severidad:** BAJA
- **Archivo:** [DulceGestion-Mobile-Flutter-V3.2.2-Sandbox-Financial-Recovery.zip](<C:/Users/EZEQUIEL SALAZAR/Downloads/DulceGestion-Mobile-Flutter-V3.2.2-Sandbox-Financial-Recovery.zip>)
- **Evidencia verificable:** SHA-256 `971C0BCD93CA372DBF188AE8F86CC63BE9D961E5036A6FD359774CAB7FE39429`; 426 entradas, 17,315,248 bytes descomprimidos; todas las entradas se leyeron hasta el final sin error de descompresión. No contiene APK. No se encontraron nombres `.env`, `key.properties`, keystore, certificados de firma ni archivos con nombres de credenciales; el escaneo acotado no detectó patrones de alta confianza. Sí incluye `android/local.properties`, sin ruta de usuario ni asignaciones de credenciales en las comprobaciones realizadas.
- **Impacto:** el ZIP no sirve para instalar ni comprobar los APK reportados; `local.properties` es configuración específica de build y no debería ser necesaria para distribuir código fuente.
- **Escenario de reproducción:** inventariar entradas del ZIP y verificar ausencia de `.apk`; leer el archivo de punta a punta.
- **Solución propuesta:** excluir `android/local.properties` del paquete y entregar APK release por separado, con hash y firma documentados. Antes de publicación, ejecutar un escáner de secretos completo sobre el artefacto final sin imprimir valores.
- **Pruebas necesarias:** repetir escaneo de secretos y comprobación de integridad del ZIP final; confirmar que contiene únicamente fuentes/documentación permitidas o los binarios explícitamente anunciados.

## 5. Contrato backend V3.6.2 y decisiones de recuperación

### Hallazgos del contrato

- **Autorización:** el cliente agrega `Authorization: Bearer ...` mediante `AuthInterceptor` ([auth_interceptor.dart](../lib/core/network/auth_interceptor.dart#L72), líneas 72–101). Las rutas backend requieren `actor: ClientUser` tanto para recuperación de pago como de tarjeta ([native_routes.py](<../../../../DulceGestion-Backend-v3.2/backend/app/modules/payments/native_routes.py#L151>), líneas 151–153 y 271–273). No se encontró una omisión de autorización en esas rutas.
- **Idempotencia:** ambas recuperaciones requieren `Idempotency-Key` con tipo UUID. El POST de pago reserva por clave y devuelve el intento previo cuando se repite la misma clave; el POST del proveedor usa la clave persistida del intento. El alta de tarjeta registra la clave en la operación de alta antes de completar la asociación externa. El contrato backend contempla proteger repetición con la **misma** clave.
- **Acciones:** la recuperación de pago puede indicar `FINALIZAR`, `CONSULTAR` o `REVISION`, más `operacion_incierta`, `puede_reintentar`, estado de pedido y reserva. La recuperación de tarjeta indica `FINALIZAR` para estado confirmado/eliminado y `REVISION` para incierto. El cliente parsea los campos, pero no hay un consumidor que aplique estas decisiones.
- **404/409:** `/pagos-nativos/recuperacion` devuelve 404 si no encuentra intento y también puede ocultar por 404 un intento cuyo contexto financiero ya no corresponde. Devuelve 409 para otra operación financiera o contexto pendiente. `/tarjetas/recuperacion` devuelve 404 si el alta no aparece, y 409 cuando una asociación requiere conciliación. En una operación cuyo POST puede haber llegado, un 404 no debe convertirse por sí solo en permiso para emitir otro POST.
- **Timeout/503:** el backend conserva la conciliación de pagos nativos como estado de revisión cuando una excepción del proveedor ocurre tras reservar el intento. El repositorio móvil clasifica timeout/red de pago como ambiguo, pero no hay caller que consulte recuperación. El alta de tarjeta convierte `DioException` en error genérico y el selector lo muestra como fallo; no hace recovery ni conserva su UUID en almacenamiento local.
- **Reintento:** `puede_reintentar` del backend se restringe a intento finalizado rechazado/cancelado, reserva activa, pedido pendiente y ausencia de otro intento financiero abierto/aprobado. Un nuevo POST financiero debe usar una clave nueva solo después de autorización explícita y una nueva tokenización. No existe esta máquina de estados en la app.

### Evaluación de PAN/CVV/token y SDK Android

- `MercadoPagoCardCaptureActivity` usa `PCIFieldState` del SDK, aplica `FLAG_SECURE` y está `android:exported="false"`. `MainActivity` es exportada como launcher. No se observó que PAN/CVV se agreguen a los extras de resultado.
- El token **sí** cruza temporalmente la frontera de Activity: `RESULT_TOKEN` → `onActivityResult` → `pending.success(mapOf("token" ...))` en el `MethodChannel`; Dart lo mantiene en un mapa y el repositorio lo usa en el cuerpo JSON del POST. Esto es transmisión necesaria para que el backend reciba el token del SDK, no persistencia. Debe mantenerse en memoria el mínimo tiempo posible y nunca registrarse ni guardarse en el journal.
- Para tarjeta guardada, el SDK genera token nuevo de CVV con el ID de tarjeta del backend; el CVV no se devuelve a Flutter. No se encontró token en `FinancialRecoveryEntry` ni en su `toJson`.
- `getCapabilities` nativo reporta `threeDsSupported=false`; no se halló evidencia de desafío 3DS funcional ni debe declararse certificación 3DS. `FLAG_SECURE` y el uso de campos del SDK tampoco constituyen certificación PCI DSS.
- La validación de URL HTTPS y host permitido de Checkout Pro en `MainActivity` permanece presente. No se encontró una redirección HTTP iniciada por esa ruta; la navegación posterior sucede en Custom Tabs/navegador y no es una política de redirect controlada por la Activity.

## 6. Cobertura de pruebas

### Ejecución realizada (secuencial, sin procesos Flutter simultáneos)

1. `flutter analyze --no-pub` — **sin incidencias**.
2. `flutter test --no-pub` — **162/162 aprobadas** (`All tests passed!`).

La cifra efectiva se obtuvo de la salida del runner; no se tomó el resultado reportado como prueba. Los seis casos nuevos cubren validación unitaria de configuraciones, aislamiento básico de claves del journal, propagación de error de escritura y parseo/header de dos endpoints mediante `Dio` stub. No ejercitan una operación financiera end-to-end.

### Casos críticos faltantes

| Prioridad | Cobertura faltante |
|---|---|
| **P0 antes de cualquier QA financiero** | Rechazo de build Staging con defines omitidos/inconsistentes y demostración de que no sale tráfico a Production; Google OAuth bloqueado por flavor nativo. |
| **P0 antes de cualquier operación financiera** | Persistencia real completada antes del POST; un fallo de persistencia debe demostrar cero solicitudes HTTP. |
| **P0** | POST aceptado por backend/proveedor y respuesta perdida; recuperación tras reinicio, cierre forzado, logout/login y cambio de cuenta; mismo UUID original durante consultas. |
| **P0** | Doble pulsación, dos instancias concurrentes, actualización simultánea de journal y repetición con misma UUID; ningún segundo POST sin `puede_reintentar=true`. |
| **P0** | Pago aprobado con pedido/reserva pendiente, estado desconocido o divergente; no mostrar éxito hasta confirmación comercial completa. |
| **P1** | Recuperación de pago y alta para 404, 409, timeout y 503; conservar operación, diferenciar `FINALIZAR`/`CONSULTAR`/`REVISION` y comprobar que no se emite otro POST automáticamente. |
| **P1** | Alta de tarjeta confirmada en backend con fallo posterior de UI/refresh, retry manual y prevención de altas duplicadas; public key ausente o capacidades desfasadas. |
| **P1** | Prueba del flujo real en Android para tarjeta nueva/guardada, callbacks duplicados, cancelación, rotación y muerte del proceso; comprobar transitoriamente token sí/PAN-CVV no por MethodChannel. |
| **P2** | Validar permisos/manifiesto/firma de variantes release; Google OAuth Production con configuración válida. La ausencia de `GOOGLE_WEB_CLIENT_ID` en un APK de validación **no** certifica OAuth: con el default vacío, el contrato falla explícitamente al autenticar. |

Las pruebas nuevas no sustituyen escenarios de integración. El test de escritura fallida llama directamente a `recordBeforePost`; no prueba que un repositorio real espere el journal. Los tests de recuperación stubbeados no demuestran autenticación, backend real, supervivencia del journal ni control de reintentos.

## 7. Entregables y documentación

- El `applicationId` coincide con lo exigido: Production `com.dulcegestion.mobile`, Staging `com.dulcegestion.mobile.staging`. Ambos tienen `versionName=3.2.2` y `versionCode=11`.
- Los manifiestos empaquetados muestran `debuggable=true`; ambas firmas verifican con esquema v2 y certificado Android Debug. Esto no equivale a una firma release.
- No se intentó instalar ninguno de los APK, no se accedió a credenciales de firma y no se inspeccionaron valores de secretos.
- El ZIP tiene documentos de Release Notes, Plan Sandbox y Release Certification, pero sus declaraciones GO contradicen el código. No tiene binarios APK ni el presente informe independiente. Incluye `android/local.properties`; eliminarlo del próximo paquete.
- La evidencia no acredita ejecución de escenarios A–G de homologación, webhooks reales, OAuth Production ni validación de un dispositivo Android físico. El plan de pruebas es una lista pendiente, no evidencia de homologación.

## 8. Dictámenes independientes

| Decisión | Dictamen | Motivo |
|---|---|---|
| Instalación QA | **NO-GO** | Solo hay APK debug y el aislamiento de entorno no falla cerrado. |
| Iniciar homologación Sandbox | **NO-GO** | El flujo nativo no llega al POST de pago; alta sin journal/recovery; no hay build release verificado. |
| Compatibilidad Checkout Pro | **NO-GO para esta entrega** | El flujo Checkout Pro preexistente sigue presente y valida su URL, pero no se certifica el APK ni el backend destino del flavor Staging. No es una afirmación de incompatibilidad intrínseca del Checkout Pro. |
| Recuperación financiera | **NO-GO** | Journal sin consumidores, recuperación sin callers, retries de alta con UUID nueva y casos ambiguos no resueltos. |
| Pagos nativos reales en Production | **NO-GO** | Requerido por el alcance y adicionalmente respaldado por PAY-01, REC-01, ENV-01 y ART-01. |

## 9. Orden recomendado de corrección (sin implementación en esta fase)

1. Cerrar ENV-01 y generar APK release Staging con origen Sandbox imposible de confundir con Production.
2. Implementar el flujo nativo de pago y alta completo, sin pantallas engañosas ni rutas que descarten el token.
3. Integrar el journal previo a cada POST y la recuperación posterior a timeout/reinicio/logout; bloquear retry salvo autorización backend.
4. Endurecer parseo/errores/concurrencia del journal y las reglas de confirmación comercial.
5. Cubrir pruebas P0/P1, ejecutar nuevamente analyze/tests secuencialmente y obtener evidencia física Sandbox sin cargos reales.
6. Producir APK release y ZIP reproducible, retirar `local.properties`, auditar firma/manifiesto y reemplazar los GO del informe previo.

