# Auditoría independiente de seguridad — DulceGestión Mobile V3.2.3+12

**Dictamen:** la remediación corrige la mayoría de los defectos de V3.2.2, pero no cierra de forma operativa la recuperación de una operación incierta y todavía falta validar el SDK de tarjetas en un dispositivo. Los APK existentes son exclusivamente Debug. No se instaló ningún APK ni se realizaron solicitudes externas, capturas, altas de tarjeta, pagos o cambios en backend.

## 1. Resumen ejecutivo

Se examinó el código, las pruebas, el respaldo V3.2.2, los AAR locales y los artefactos entregados. Se ejecutaron secuencialmente `flutter analyze --no-pub` y `flutter test --no-pub -r expanded`. El análisis terminó sin incidencias y el runner aprobó **194/194 pruebas**. Los hashes esperados de los dos APK Debug y del ZIP coinciden.

Resultado de los diez hallazgos de la auditoría anterior:

- **Cerrados en código/documentación:** ENV-01, PAY-01, JRN-01, FIN-01, AND-01, DOC-01 y ZIP-01.
- **Parcialmente cerrado:** REC-01. El journal ahora se escribe, verifica y consulta antes/después de operaciones mutables; sin embargo, una entrada persistida cuando el POST nunca alcanzó el backend puede permanecer bloqueada indefinidamente. El GET contractual devuelve 404, el cliente la conserva y no hay un procedimiento operativo completo con autoridad/datos de resolución que garantice un cierre seguro.
- **Parcialmente cerrado:** SDK-01. Se eliminó la marca fija y se deriva marca/tipo de metadatos del SDK; no se verificó en dispositivo si el token de tarjeta guardada ofrece BIN/metadatos suficientes para todas las marcas y tipos.
- **Bloqueado, no corregido:** ART-01. No hay APK Release ni firma de distribución autorizada. Esto impide QA Release y distribución, pero **no impide por sí solo** probar internamente un APK Staging Debug firmado con la clave Android Debug en Sandbox.

La afirmación de “8 hallazgos corregidos” no se sostiene literalmente como cierre independiente: hay **7 cerrados, 2 parciales y 1 bloqueado**. Una diferencia de `liveMode` desconocido merece seguimiento: `null` no bloquea la tokenización, aunque no hay evidencia de que esto haya causado una operación Production.

### Dictamen resumido

| Alcance | Dictamen independiente |
|---|---|
| Instalación QA Debug no transaccional | **GO limitado** para `app-staging-debug.apk` en equipo interno aislado, API 24+, verificando identidad, banner y servidor. No habilita QA financiero. |
| Validación de captura nativa en dispositivo | **GO condicionado** solo con Staging Debug, dispositivo de prueba y datos de tarjeta de prueba Sandbox; no introducir tarjeta real ni enviar pago/alta. Esta prueba es necesaria para cerrar SDK-01. |
| Homologación financiera Sandbox | **NO-GO** como homologación. Sí se permiten pruebas locales/no transaccionales y captura técnica controlada; falta evidencia física y operativa de recuperación/contrato desplegado. |
| Recuperación financiera | **NO-GO** para uso operativo hasta definir y probar resolución segura de entradas huérfanas/404, continuidad tras reinicio y conciliación con el backend desplegado. |
| Checkout Pro | **GO** para regresión local simulada; **NO-GO** para homologación remota o aprobación de transacciones. |
| QA Release | **NO-GO**: no hay artefacto Release firmado y verificado. |
| Distribución Production | **NO-GO**: solo hay Debug, sin firma de distribución. |
| Pagos nativos reales en Production | **NO-GO** sin homologación financiera independiente y aprobación expresa. |

No se afirma certificación PCI DSS, 3DS ni homologación de Mercado Pago.

## 2. Alcance y metodología

Se leyeron los diez documentos requeridos de V3.2.3 y el informe de auditoría V3.2.2. Se inspeccionaron los flujos Flutter, Kotlin, manifiestos fusionados, pruebas, configuración de build, biblioteca AAR Core Methods 1.0.4 y backend local FastAPI 3.6.2. Para la inspección de APIs del SDK se examinó `classes.jar` del AAR mediante `javap`; no se infirieron métodos inexistentes.

Se comparó el inventario de pruebas del workspace con el respaldo V3.2.2. No se borraron archivos de prueba originales y no se detectó reducción neta de assertions en los archivos modificados. Se observaron **31 archivos Dart de pruebas originales**, de los cuales siete tienen cambios y los demás permanecen sin cambios. El informe de pruebas registra 162 casos base y 194 finales. No se ejecutó el respaldo como un segundo workspace/suite independiente: la conservación de los 162 casos se sustenta en el runner registrado y en la comparación estructural, no en una re-ejecución independiente del respaldo.

La revisión del ZIP fue de solo lectura: 482 entradas, 20.821.921 bytes descomprimidos, sin APK, `local.properties`, archivos de firma, `.env` o `google-services.json`; no se hallaron coincidencias de alta confianza en los patrones revisados. Es un análisis acotado y no equivale a garantía de ausencia de secretos.

**Limitaciones:** no había dispositivo Android ni emulador conectado (`flutter devices` solo mostró Windows, Chrome y Edge). No se realizaron llamadas HTTP externas al backend, Google o Mercado Pago. Las pruebas Flutter de red/finanzas son unitarias, de widgets o con transporte/servidor simulado. No son pruebas instrumentadas Android, PCI Fields en equipo físico, webhooks ni transacciones.

Las referencias a código a continuación señalan archivos y líneas de la versión inspeccionada; los contratos backend se contrastaron directamente en el árbol de lectura local:

- `C:\Users\EZEQUIEL SALAZAR\Downloads\DulceGestion-Backend-v3.2\backend\app\main.py`
- `C:\Users\EZEQUIEL SALAZAR\Downloads\DulceGestion-Backend-v3.2\backend\app\modules\payments\native_routes.py`
- `C:\Users\EZEQUIEL SALAZAR\Downloads\DulceGestion-Backend-v3.2\backend\docs\DulceGestion-Backend-V3.6.2-OpenAPI.json`

## 3. Resultados de pruebas y afirmaciones de entrega

### Pruebas ejecutadas

1. `flutter analyze --no-pub` — **exit code 0, sin incidencias**.
2. `flutter test --no-pub -r expanded` — **194 aprobadas, 0 fallidas, 0 omitidas**, exit code 0.

Los comandos se ejecutaron secuencialmente; no hubo procesos Flutter simultáneos. El informe de entrega desglosa 162 casos base y 32 adicionales: 28 en `test/unit/v323_financial_test.dart`, dos en `test/unit/v323_bootstrap_test.dart` y dos en `test/widgets/commercial_payment_test.dart`.

Las pruebas nuevas ejercitan validación de configuración, redirects/destinos externos con Dio simulado, modos restaurados, orden de journal antes de POST, errores de almacenamiento, corrupción, concurrencia dentro del isolate, cambio de sesión, estados HTTP de recuperación y guardas para reintento. Los casos de bootstrap verifican fallos cruzados entre defines/flavor y el caso de canal inválido; `v323_financial_test.dart` verifica que el adaptador simulado no transmite destinos externos y que las llamadas simuladas conservan UUID/datos esperados.

**Límites de cobertura:** no prueban arranque Android instalado, el transporte físico con un contador de solicitudes, reinicio/muerte real del proceso, almacenamiento cifrado tras corte, Mercado Pago real, callbacks Android bajo recreation, ni respuesta de un backend desplegado. En consecuencia, 194 pruebas aprobadas no equivalen a homologación.

### Comparación con V3.2.2 y cambios declarados

El respaldo conserva los tests originales; en los cambios examinados no se encontró eliminación neta de assertions. Hay cambios en siete archivos de pruebas, principalmente fixtures y nuevas capacidades/casos. La cifra de 162 originales se mantiene de acuerdo con el informe base y el runner, pero no se certifica con una ejecución separada del ZIP V3.2.2.

El inventario comparativo encontró **36 archivos preexistentes modificados** y ningún archivo del baseline faltante; los **66 nuevos archivos declarados** se reconciliaron con el conjunto de entrega. La diferencia amplia del inventario del workspace también incluye rutas generadas/locales y archivos de respaldo/paquete, que no deben contabilizarse como cambios de producto. Por ello, la cifra “36 modificados / 66 creados” es consistente con los cambios declarados, no significa que cada archivo local no-baseline sea un cambio fuente del release.

## 4. Aislamiento de ambientes y cero solicitudes

### Recorrido verificado

- [`main.dart`](../lib/main.dart#L4) invoca `bootstrap()`.
- [`bootstrap.dart`](../lib/bootstrap.dart#L10) inicializa Flutter y solicita `getEnvironmentInfo` al canal nativo antes de crear `ProviderScope`, leer SharedPreferences o ejecutar `DulceGestionApp`.
- [`app_config.dart`](../lib/core/config/app_config.dart#L64) valida que el ambiente y URL coincidan exactamente y, cuando hay identidad nativa, que flavor, paquete y URL autorizada coincidan.
- [`NativePaymentChannelHandler.kt`](../android/app/src/main/kotlin/com/dulcegestion/mobile/NativePaymentChannelHandler.kt#L93) informa paquete, flavor, `FLAVOR_ENV`, `APPLICATION_ID` y `AUTHORIZED_API_URL` generados por flavor.
- Si la lectura del canal o `matchesAndroid` falla, `bootstrap` presenta una pantalla de configuración inválida y retorna antes de construir el árbol de providers. Por esa ruta no se crea el cliente HTTP de la aplicación.
- [`DioClient`](../lib/core/network/dio_client.dart#L9) fija `AppConfig.apiBaseUrl` y agrega `OriginGuard` antes del interceptor de autenticación.
- [`OriginGuard`](../lib/core/network/origin_guard.dart#L8) solo deja pasar HTTPS al origen exacto autorizado; rechaza usuario/puerto/fragmento, host externo y `/auth/google` en Staging. Desactiva redirects automáticos y establece cero redirects.
- La renovación de token de [`ApiTokenRefreshAdapter`](../lib/features/auth/domain/services/external_auth_contract.dart#L199) construye su Dio con el mismo `baseUrl` y `OriginGuard`; los reintentos de una solicitud usan el Dio protegido. No se detectó una excepción de refresh que permita elegir un origen arbitrario.
- [`MainActivity.kt`](../android/app/src/main/kotlin/com/dulcegestion/mobile/MainActivity.kt#L127) bloquea Google OAuth salvo flavor Production **y** `packageName == com.dulcegestion.mobile`; comprueba también `serverClientId` y nonce. El gate nativo no depende únicamente de `APP_ENV`.

### Conclusión sobre tráfico

La combinación de guardas de arranque y origen evita solicitudes HTTP de aplicación con configuración incompatible: si el dato nativo no concuerda, la app termina el bootstrap antes de crear proveedores; si una URL absoluta intenta saltarse el base URL, `OriginGuard` la rechaza antes del adapter y no sigue redirects. Las pruebas `v323_bootstrap_test.dart` y `v323_financial_test.dart` aportan comprobación con doubles de la secuencia y del contador de llamadas.

La frase **“cero solicitudes HTTP” queda demostrada para el flujo Flutter cubierto por código y transporte simulado**, no como una medición en APK real ni para tráfico de SDK de terceros al inicializarse. No se hizo captura de red de dispositivo. El orden de autenticación/refresh y el rechazo de `/auth/google` en Staging también se verificaron estáticamente.

## 5. Integración financiera

### Recorrido y modalidades

El checkout convierte la selección a `PurchaseMode` en [`checkout_screen.dart`](../lib/features/checkout/presentation/screens/checkout_screen.dart#L231). [`PurchaseReference`](../lib/features/payments/data/commercial_payment.dart#L330) persiste modo y `cardId` junto con método comercial, UUID de checkout y UUID separado para Checkout Pro; `fromJson` los restaura y `effectiveMode` conserva compatibilidad con operaciones históricas. [`PurchaseScreen`](../lib/features/payments/presentation/screens/purchase_screen.dart#L200) compara el pedido, método comercial y modo restaurado antes de iniciar la operación.

Para tarjeta nueva y guardada, la pantalla llama [`FinancialCoordinator.pay`](../lib/features/payments/data/financial_coordinator.dart#L214); el tipo de captura cambia a `new_card_payment` o `saved_card_cvv`, y la tarjeta guardada vuelve a validarse por ID interno, referencia SDK y marca. El coordinator registra antes del POST y llama al gateway con UUID e ID interno opcional. Para guardar una tarjeta, `enroll` solicita consentimiento, captura token y usa operación/UUID independiente. El repositorio traduce los datos al contrato FastAPI.

Checkout Pro queda separado: `PurchaseScreen` usa POST/GET alojado y comprueba la URL autorizada. SPEI mantiene ruta de instrucciones de pago y contra entrega mantiene el flujo comercial de pedido sin tokenización nativa. El método seleccionado no se sustituye al restaurar: el tracking debe coincidir con `op.method`, y la ruta para tarjeta verifica que el `cardId` esté presente únicamente en modo de tarjeta guardada. La prueba widget incluye restauración de modo/IDs y rutas de SPEI; no acredita el flujo real del proveedor.

### Idempotencia y duplicados

Se distinguen la idempotencia comercial del checkout/creación del pedido y la financiera para pago nativo/alta. El journal crea UUID financiero, aísla por cuenta, ambiente y URL, escribe y relee el valor antes de POST. El servidor de pagos limita intentos y la recuperación evalúa si un nuevo intento fue expresamente autorizado. El nuevo token/UUID solo se crea para retry confirmado. La ruta de cartera es independiente del pago y no se activa al pagar con tarjeta nueva.

La prevención de doble toque opera mediante exclusión por cuenta/pedido en el coordinator. La exclusión es estática por isolate, y las pruebas concurrentes corren en el isolate del runner: no acreditan exclusión entre procesos o isolates distintos. En Android estándar el flujo de aplicación se ejecuta en el isolate principal; no se afirma garantía de lock distribuido.

El alta y pago requieren token de SDK y no guardan PAN/CVV en `PurchaseReference` ni en el journal financiero. La request de pago entrega tarjeta interna opcional (`tarjeta_id`), marca/tipo, token efímero y la clave idempotente.

## 6. Financial Recovery Journal

### Controles implementados

En [`financial_recovery_journal.dart`](../lib/features/payments/data/financial_recovery_journal.dart#L116), la clave queda particionada por ambiente, API y usuario. La cola estática serializa acceso de instancias del isolate. `recordBeforePost` valida schema, contexto, UUID y unicidad, escribe y exige lectura idéntica antes de retornar. Errores de lectura/corrupción bloquean la operación y la cuarentena conserva el valor original; no se interpreta error de lectura como lista vacía. La entrada no incluye token/PAN/CVV.

El coordinator comprueba sesión antes y después de awaits de captura/red y particiona por cuenta; una respuesta tardía tras cambio de titular no pasa la verificación `current()`. El logout/cambio de sesión no borra automáticamente el journal. La restauración recorre pendientes con la cuenta activa; pago restaurado sin total local solo consulta y queda en revisión al no coincidir el total esperado. Errores en `restore()` conservan la entrada y no generan nuevo POST. Operaciones inciertas no se eliminan por timeout, corrupción, 404 o simple cierre de sesión.

La autorización de reintento exige respuesta terminal backend coherente, `FINALIZAR`, pago rechazado/cancelado, pedido pendiente, reserva activa y autorización explícita (`puede_reintentar`). El nuevo intento reemplaza la referencia anterior en una sola escritura verificada y usa token/UUID nuevo. No se observó una sustitución automática de UUID en caso incierto.

### Ventanas de fallo y limitación operativa (REC-01 parcial)

Existe una ventana inevitable entre escritura local y recepción del servidor: una caída después de `recordBeforePost` pero antes de que el POST salga deja una operación local sin intento remoto. El GET de pago devuelve 404 si no encuentra la clave. En ese escenario `restore` no elimina la entrada ni repite POST, por lo que evita un cobro duplicado, pero bloquea el pedido. La guía recomienda escalar al responsable de conciliación; no existe endpoint/acción local ni protocolo operacional suficientemente especificado para que ese responsable determine, con evidencia del backend/proveedor, cuándo es seguro liberar la operación. Para altas inciertas, la guía reconoce que no hay ruta contractual local de desbloqueo.

El flujo comercial aprobado actual conserva el journal financiero hasta guardar cambios locales y después lo cierra; si falla una escritura intermedia, la recuperación conserva la referencia y el flujo vuelve a consultar. No se encontró una ventana que descarte automáticamente un pago pendiente. No obstante, la supervivencia real de estas transiciones ante muerte del proceso/almacenamiento no se verificó en Android.

**Resultado REC-01:** la causa de “no se persiste ni consume journal” fue corregida. La causa operacional más profunda —un pendiente sin POST remoto o un 404 que no se puede resolver con autoridad remota demostrada— permanece abierta. No se recomienda descartar automáticamente registros ni permitir retry por el mero hecho de recibir 404.

**Pasos de resolución requeridos:** definir un runbook con roles y evidencia autorizada para consultar clave/operación en backend y proveedor; diferenciar “POST no recibido” de “aceptado pero no indexado”; habilitar decisión terminal firmada/contractual que libere o reintente; mantener la clave bloqueada hasta esa prueba; probar reinicio/cambio de cuenta y escenarios de no-post, timeout y aceptación con respuesta perdida.

## 7. Mercado Pago SDK y captura

### APIs y clasificación

La inspección de `Core Methods 1.0.4` confirma `CardToken.firstSixDigits`, `CardToken.liveMode`, `CoreMethods.getPaymentMethods(String)` y los campos `PaymentMethod.id` / `PaymentMethod.paymentTypeId`. [`MercadoPagoSdkBridge.methodFor`](../android/app/src/main/kotlin/com/dulcegestion/mobile/MercadoPagoSdkBridge.kt#L42) deriva BIN del token, consulta métodos, exige resultado inequívoco y acepta `visa`/`master` más `credit_card`/`debit_card`; no devuelve una marca fija. Las respuestas ausentes, ambiguas y tipos/marcas no admitidos fallan cerradas.

No hay dependencia circular: primero se genera token y luego se obtiene `firstSixDigits` y se consulta el método de pago. La tokenización de tarjeta guardada usa `cardId` y PCI field de CVV; después se pide al SDK la misma metadata. No se puede afirmar, sin dispositivo, que el token de CVV siempre devuelva BIN y todos los metadatos para Visa/Mastercard crédito/débito. En caso de metadata ausente o ambigua, el flujo bloquea el pago en vez de adivinar.

### Hallazgo residual del modo de ambiente

En [`MercadoPagoSdkBridge.kt`](../android/app/src/main/kotlin/com/dulcegestion/mobile/MercadoPagoSdkBridge.kt#L42-L45), el AAR tipa `liveMode` como `Boolean?`, pero el guard solo descarta `true`. `null` pasa la condición y el token continúa a consulta de medios de pago. No demuestra enrutamiento/cargo Production ni que el token Staging pueda ser aceptado por backend; sí significa que la aplicación no verifica explícitamente Sandbox cuando el SDK devuelve modo desconocido. **Recomendación:** denegar `null` y aceptar exclusivamente `false` en Staging después de confirmar el contrato SDK, además de comprobar que las capacidades/public key corresponden al ambiente.

### Prueba física requerida para cerrar SDK-01

En un dispositivo Android aislado instalar únicamente el Staging Debug auditado; confirmar visualmente application ID, flavor, banner y host; usar tarjetas de prueba oficiales Sandbox para Visa/Mastercard y escenarios crédito/débito, y la tarjeta guardada Sandbox con CVV. Registrar, sin PAN/CVV/token, si tokenización finaliza, si `firstSixDigits` existe, valor booleano/no disponible de `liveMode`, número de `PaymentMethod` devueltos, `id` y `paymentTypeId`; verificar bloqueo ante metadata desconocida/ambigua. Confirmar que no se emite POST de pago ni alta. No usar tarjetas reales. Capturar evidencia técnica redactada, versión del SDK y modelo/API Android. Sin ese resultado, mantener SDK-01 parcial.

## 8. Datos financieros y superficie Android

- PAN, expiración y CVV se capturan mediante `PCIFieldState` en `MercadoPagoCardCaptureActivity`; no se observan campos financieros editables Flutter activos en el flujo actual. La Activity aplica `FLAG_SECURE` y aborta si no logra conservarlo.
- Los extras del Intent transportan clave pública, modo, importe de display, ID de tarjeta SDK y últimos cuatro. No transportan PAN/CVV. La Activity de captura aparece `android:exported="false"` en `AndroidManifest.xml:47`; la Activity de launcher `MainActivity` es exportada.
- El resultado de Activity/MethodChannel contiene token efímero, marca, tipo y modo, no PAN/CVV. El token pasa temporalmente por memoria de Kotlin/Dart y por el cuerpo HTTPS a backend; eso es transmisión necesaria distinta de persistencia. El journal y `purchase.v4` no serializan token. La respuesta temporal del token se elimina del Intent tras leerlo.
- La búsqueda de logs/interceptores revisados no encontró logging intencional de token, PAN o CVV. Los errores se presentan como mensajes genéricos; hay catches de SDK que no exponen valores sensibles. Esto no sustituye pruebas instrumentadas de logcat, crash reports, analytics ni inspección de heap.
- La Activity rechaza recreation con `savedInstanceState != null`; por tanto, recreation puede cancelar la captura, pero no restaura los campos sensibles. Muerte del proceso y callback tardío no se probaron en dispositivo.
- `FLAG_SECURE`, campos PCI del SDK y tokenización no acreditan certificación PCI DSS. No se encontró soporte 3DS; las capacidades nativas indican `threeDsSupported=false`.

## 9. Contrato FastAPI 3.6.2

Las rutas de recuperación **sí están registradas**: `app/main.py:133` incluye `native_router`; el router contiene los handlers de recuperación en `native_routes.py` (pago alrededor de líneas 151–168; cartera alrededor de 265–273). La especificación versionada `DulceGestion-Backend-V3.6.2-OpenAPI.json` incluye pago en línea 562 y cartera en línea 925. `docs/openapi.json` indica versión **3.6.0**, por lo que su ausencia de esas rutas es un JSON versionado desactualizado, no prueba de que FastAPI no las registre.

El orden del router coloca la ruta exacta `/movil/pedidos/{oid}/pagos-nativos/recuperacion` antes de `/movil/pedidos/{oid}/pagos-nativos/{pid}`; `recuperacion` no se captura como un ID positivo. La recuperación de tarjeta también es una ruta exacta distinta de las rutas `/{card_id}`.

Ambos GET usan Bearer de cliente y requieren el UUID original en header `Idempotency-Key`. Pago retorna `RecoveredPayment` (campos del pago más `estado_intento` y `operacion_incierta`); tarjeta retorna `EnrollmentRecovery` con `accion`, `estado` y tarjeta opcional. El cliente conserva el mismo UUID y mapea estados terminales a cierre; `CONSULTAR` permite consultas acotadas, `REVISION` e inconsistencias conservan bloqueo; los errores HTTP no generan automáticamente otro POST según las pruebas simuladas. El 404 de intento/alta no prueba por sí mismo que el POST nunca llegó y debe seguir siendo incierto desde el cliente.

El contrato local no demuestra que esas rutas estén desplegadas en el servicio remoto ni que el entorno remoto tenga la misma versión. No se hicieron requests externas. Se recomienda regenerar/publicar `docs/openapi.json` desde FastAPI 3.6.2 para evitar documentación ambigua.

## 10. APK, ZIP, manifiestos y permisos

Los artefactos existentes no se recompilaron. Los tres hashes SHA-256 esperados **coinciden**:

| Artefacto | SHA-256 verificado | Resultado |
|---|---|---|
| `build/app/outputs/flutter-apk/app-staging-debug.apk` | `CFC40E1B973A0B1D753A80F62DE8CF48325EFB4E40B395E638536B55F864D889` | Coincide |
| `build/app/outputs/flutter-apk/app-production-debug.apk` | `62F89DACBF05F8AAE840717B42C9114AAC05CFA71166724FF669289107426A71` | Coincide |
| `DulceGestion-Mobile-Flutter-V3.2.3-Financial-Security-Native-Payments.zip` | `1C128AA6837B4508558D5AB881AB3B0947B57E7C9528DB1DA5F1766DFC0C99F0` | Coincide |

Ambos APK tienen `versionName=3.2.3`, `versionCode=12`, `minSdk efectivo=24`, `debuggable=true`, `allowBackup=false` y `usesCleartextTraffic=false`. Los package IDs son `com.dulcegestion.mobile.staging` y `com.dulcegestion.mobile`. Verificación APK Signature Scheme v2 exitosa; certificado `Android Debug`, digest SHA-256 `1aecd825c4d7914481908eedcb5c5564495a23952b2c9b1a2a0de19bbe90ea22`. La Activity de captura está no exportada; los componentes restantes del manifiesto se revisaron en el manifest dump. No existe APK Release auditado. Las identidades/versiones/flavors y URLs autorizadas corresponden a sus respectivos BuildConfig.

El ZIP no es instalable (no incluye APK) y su inventario coincide con el paquete de código/documentación. La comparación de seis archivos fuente críticos con el workspace confirmó igualdad byte a byte. El escaneo de nombres/patrones no detectó secretos de alta confianza; no debe interpretarse como escaneo exhaustivo.

### `AD_ID`

El merger report `build/app/outputs/logs/manifest-merger-staging-debug-report.txt:614-617` atribuye `com.google.android.gms.permission.AD_ID` a `com.google.android.gms:play-services-ads-identifier:17.1.0`. El árbol de dependencias lo relaciona con `com.mercadolibre.android.device:sdk:4.0.1`; el AAR incluye `AdvertisingIdCollector` que consulta `getAdvertisingIdInfo` y el `DataCollectorManager` lo referencia. No se encontró una función publicitaria propia de DulceGestión.

Por esa referencia, el permiso parece formar parte de recolección/identificación del SDK de dispositivo (potencial señal antifraude/telemetría), no ser manifiestamente huérfano. No se pudo demostrar que la captura de tarjeta requiera ese dato ni qué operación lo active. No se eliminó ni se modificó dependencia. El propietario debe confirmar con Mercado Pago el uso efectivo y revisar aviso de privacidad/Data Safety y consentimiento aplicable antes de distribuir. La presencia del permiso no es por sí sola evidencia de publicidad ni de uso de datos por la app.

## 11. Matriz de los diez hallazgos originales

| ID | Severidad original | Evaluación independiente | Evidencia actual y cierre |
|---|---|---|---|
| ENV-01 | Alta | **Corregido** | `bootstrap.dart:10-36`, `app_config.dart:64-103`, `origin_guard.dart:4-24`, `dio_client.dart:11-35`; valida información nativa antes de montar providers, restringe origen y redirects. Los tests son simulados, no medición Android. |
| PAY-01 | Alta | **Corregido en integración** | `checkout_screen.dart:231-317`, `commercial_payment.dart:330-418`, `purchase_screen.dart:200-251`, `financial_coordinator.dart:214-250`; conserva método/tarjeta y conecta tarjeta nueva/guardada a coordinator y POST. La identificación del SDK en dispositivo queda como residual SDK-01. |
| REC-01 | Alta | **Parcial** | `financial_coordinator.dart:54-70, 192-310`, `financial_recovery_journal.dart:118-231`; persistencia/lectura/consulta y recuperación existen, pero 404 tras entrada local sin POST conserva una referencia sin mecanismo operacional contractual demostrado para resolverla. |
| JRN-01 | Media | **Corregido con límite declarado** | `financial_recovery_journal.dart:137-205, 247-281`; errores no se transforman en vacío, corrupción bloquea y se conserva, serialización estática compartida entre instancias del isolate. No acredita coordinación inter-isolate/proceso ni persistencia física tras corte. |
| FIN-01 | Media | **Corregido** | `commercial_payment.dart:168-224` y `financial_coordinator.dart:273-310`; éxito exige estado terminal coherente, monto/moneda y ausencia de incertidumbre. La prueba usa responses sintéticas. |
| AND-01 | Media | **Corregido** | `MercadoPagoCardCaptureActivity.kt:53-80, 144-146, 294-320`; captura PCI nativa, `FLAG_SECURE`, sin devolución de PAN/CVV; el flujo Flutter ya no mantiene formularios PAN/CVV activos. Pendiente validación en dispositivo. |
| SDK-01 | Media | **Parcial** | `MercadoPagoSdkBridge.kt:42-52`, `MercadoPagoCardCaptureActivity.kt:300-320`; marca/tipo se derivan de metadatos reales del AAR y se rechazan resultados ambiguos. Falta prueba física, especialmente tarjeta guardada; `liveMode=null` no se rechaza (hallazgo adicional). |
| ART-01 | Alta | **Bloqueado** | `android/app/build.gradle.kts:35-84` y `BUILD_AND_INSTALLATION_V3.2.3.md`; solo APK Debug. Sin firma release no hay QA Release/distribución, pero Android Debug permite pruebas internas Sandbox controladas. |
| DOC-01 | Alta | **Corregido** | `RELEASE_CERTIFICATION_V3.2.3.md` separa QA Debug limitado, QA Release, recuperación, homologación y distribución; el presente dictamen vuelve a restringir homologación/operación con evidencia local. |
| ZIP-01 | Baja | **Corregido** | ZIP actual íntegro y hash esperado; sin `local.properties`, APK, archivos de firma ni secretos detectados por los patrones revisados. El archivo no debe presentarse como artefacto instalable. |

## 12. Hallazgo adicional y riesgos residuales

### MP-ENV-01 — `liveMode` nulo no falla cerrado

- **Severidad:** 🟡 MEDIUM
- **Evidencia:** [`MercadoPagoSdkBridge.kt:42-45`](../android/app/src/main/kotlin/com/dulcegestion/mobile/MercadoPagoSdkBridge.kt#L42); API AAR devuelve `Boolean?`, condición actual rechaza únicamente `true`.
- **Escenario:** SDK devuelve token con `liveMode == null`; `methodFor` continúa a `getPaymentMethods` y puede devolver marca/tipo, aceptándose el resultado.
- **Impacto:** se acepta metadata de ambiente no verificada en Staging. No se probó que ocurra con tarjetas reales ni que cause cargo Production; la separación de URLs/flavor/backend sigue aplicándose.
- **Corrección recomendada:** exigir `liveMode == false` en Staging; si es nulo o verdadero, bloquear y conservar operación para revisión. Confirmar comportamiento con el SDK y captura física antes de cerrar.
- **Confianza:** 9/10 en la ruta lógica; sin evidencia de explotación o transacción.

### Riesgos residuales no declarados como vulnerabilidades demostradas

1. Pendiente local con POST no enviado o GET 404 bloqueado sin resolución contractual demostrada.
2. Metadatos de BIN/tipo para tarjeta guardada y clasificación de crédito/débito sin comprobación física.
3. Ciclo de vida y persistencia real del journal no sometidos a pruebas de dispositivo, process death y almacenamiento.
4. Verificación de backend estática: rutas OpenAPI/source presentes, despliegue no comprobado.
5. Escaneo de secretos del ZIP acotado; no garantiza ausencia absoluta.
6. `AD_ID` necesita confirmación de propósito efectivo y revisión de privacidad.
7. El certificado Android Debug no valida configuración, firma ni comportamiento Release.

## 13. Próximos pasos exactos

1. Mantener bloqueados pagos nativos Production, homologación financiera y distribución Production.
2. Definir procedimiento contractual de resolución de journal para POST no recibido, 404, timeout, 409 y alta incierta; incluir evidencia backend/proveedor, responsable y autorización explícita de retry/cierre. No borrar referencias automáticamente.
3. Ejecutar el protocolo de dispositivo de la sección 7 con tarjetas Sandbox, sin POST de pago ni alta; conservar evidencia redactada de metadata y de `liveMode`.
4. Exigir `liveMode` conocido y coherente con Staging, con test de bloqueo para `null`.
5. Ejecutar pruebas Android instrumentadas de persistencia/reinicio/cambio de cuenta y fallos entre respuesta backend, actualización comercial y cierre de journal.
6. Verificar de forma autenticada y controlada las rutas del backend desplegado contra 3.6.2; no inferir despliegue desde OpenAPI local. Regenerar `docs/openapi.json` desde la versión vigente.
7. Obtener confirmación de Mercado Pago sobre `AD_ID`, documentar el uso real y validar divulgación de privacidad.
8. Cuando se autorice, producir APK Release con certificado gestionado externamente, verificar firma/manifiesto/BuildConfig y repetir certificación antes de QA Release o distribución.

**Conclusión final:** la compilación, análisis, regresiones simuladas, hashes y la mayor parte de las correcciones son verificables. El estado actual soporta QA interno limitado y validación técnica no transaccional en Sandbox con APK Debug. No soporta aún homologación Sandbox, recuperación operativa, QA Release ni distribución Production. Pagos nativos reales en Production permanecen **NO-GO**.
