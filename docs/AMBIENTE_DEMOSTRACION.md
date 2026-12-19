# DulceGestión: ambiente integral de demostración

El Staging existente (`dulcegestion-staging-v365` y su proyecto Supabase) es el ambiente oficial de demostración.

- Todos los pagos electrónicos usan **exclusivamente Mercado Pago Sandbox**.
- Producción (`cadena-reposteria`) queda aislada como plantilla comercial para la empresa que adquiera el sistema.

| Componente | Demostración | Comercial |
|---|---|---|
| Backend | `dulcegestion-staging-v365.onrender.com` (`APP_ENV=staging`) | `cadena-reposteria.onrender.com` (`APP_ENV=production`) |
| Base de datos | Proyecto Supabase de Staging | Proyecto Supabase de producción |
| Angular | Proyecto Vercel de demostración, build `--configuration demo` | Proyecto Vercel actual, build por defecto (`production`) |
| Flutter | Flavor `staging` (`com.dulcegestion.mobile.staging`, "DulceGestión Demo") | Flavor `production` (`com.dulcegestion.mobile`) |
| Mercado Pago | Sandbox: cuentas y credenciales de prueba | Credenciales del comprador (pendiente) |

## 1. Identificación del ambiente

- **Angular:** `frontend/config/demo/config.json` declara `"entorno": "demo"`. La aplicación muestra un distintivo discreto: "Demostración · Pagos simulados con Mercado Pago Sandbox".
  - El build comercial no declara `entorno` y no muestra nada.
  - Cualquier otro valor de `entorno` detiene el arranque.
- **Tickets:** con `APP_ENV=staging` cambian tres cosas.
  - El ticket se titula "DEMOSTRACIÓN · SIN VALOR COMERCIAL".
  - El aviso cambia a "Documento de demostración sin valor comercial ni fiscal".
  - Cada pago se etiqueta según su proveedor real:
    - `proveedor = MERCADO_PAGO` → "Pago electrónico simulado (Mercado Pago Sandbox)".
    - Efectivo, SPEI y cualquier otro pago interno → "Pago registrado en demostración, sin cargo electrónico". Un pago en efectivo nunca se etiqueta como Sandbox.

  En `production` (y en `test`) el ticket es idéntico al comercial anterior. Lo cubre `backend/tests/commercial/test_demo_tickets.py`.
- **Flutter (`staging`):** banner de esquina "DEMO", banner de flujo financiero "DEMOSTRACIÓN · SANDBOX" y nombre de app "DulceGestión Demo". El identificador de paquete no cambia.

## 2. Configuración de Staging como demostración

No se ha modificado ninguna variable. Esta es la configuración objetivo:

| Variable | Valor |
|---|---|
| `APP_ENV` | `staging` |
| `MERCADO_PAGO_ENVIRONMENT` | `test` |
| `MERCADO_PAGO_HOMOLOGACION` | `true` |
| `MP_NATIVE_*` (5) | Las validadas: vendedor de prueba `3901701453` y aplicación `1207026765573677`. El código exige exactamente esa identidad cuando reconoce IDs Sandbox |
| `MERCADO_PAGO_NATIVE_PAYMENTS_ENABLED` | `true` |
| `MERCADO_PAGO_SAVED_CARDS_ENABLED` | `false` |
| `MERCADO_PAGO_NATIVE_QA_RESTRICTED` | `false` |
| `MERCADO_PAGO_NATIVE_QA_ALLOWLIST` | `[]`. Una lista con IDs sigue restringiendo aunque la variable anterior sea `false` |
| `MERCADO_PAGO_ENABLED` | `true` |
| `MP_PRO_ACCESS_TOKEN`, `MP_PRO_APPLICATION_ID`, `MP_PRO_COLLECTOR_ID`, `MP_PRO_WEBHOOK_SECRET` | Credenciales de prueba de la aplicación Checkout Pro Sandbox, del mismo vendedor de prueba. Sin variables `MERCADO_PAGO_*` históricas |
| `MERCADO_PAGO_NOTIFICATION_URL` | `https://dulcegestion-staging-v365.onrender.com/webhooks/mercado-pago` |
| `MERCADO_PAGO_SUCCESS_URL` | `https://<angular-demo>/pago/exitoso` |
| `MERCADO_PAGO_FAILURE_URL` | `https://<angular-demo>/pago/rechazado` |
| `MERCADO_PAGO_PENDING_URL` | `https://<angular-demo>/pago/pendiente` |
| `CORS_ORIGINS` | Incluir `https://<angular-demo>` |
| `PORTAL_URL` | `https://<angular-demo>` |
| `ADMINISTRACION_HABILITADA` | `true` |
| `MP_WEBHOOK_HMAC_DIAGNOSTICS`, `MP_WEBHOOK_HMAC_DIAGNOSTICS_CROSS_PROFILE` | `false` o ausentes |
| `OSRM_BASE_URL` | Ver la sección 5 |

Los pagos con Checkout Pro Sandbox se completan con una **cuenta compradora de prueba** de Mercado Pago, nunca con una cuenta real.

**Vercel (proyecto nuevo de demostración):**
- Root Directory `frontend`.
- Build Command `pnpm ng build --configuration demo`.
- Output Directory `dist/dulcegestion-web/browser`.
- Sin variables.

### Desactivar la restricción QA no debilita el aislamiento

- `MERCADO_PAGO_NATIVE_QA_RESTRICTED` y `MERCADO_PAGO_NATIVE_QA_ALLOWLIST` solo deciden **qué usuarios** ven el pago nativo (`PaymentProfileRegistry.qa_access_allowed`). No intervienen en la elección de credenciales.
- Tres condiciones del código impiden usar el pago nativo con credenciales productivas en Staging:
  1. `homologacion_aislada` exige `APP_ENV` en `test`/`staging` **y** `MERCADO_PAGO_ENVIRONMENT=test`. Sin eso, `ANDROID_ORDERS_VALIDATED=False` bloquea el pago nativo.
  2. El validador de configuración impide arrancar con `MERCADO_PAGO_ENVIRONMENT=production` si `APP_ENV` no es `production`.
  3. Si los IDs nativos coinciden con alguna identidad Sandbox conocida, se exige la identidad Sandbox completa.

### Guard de identidad Sandbox

Está en `backend/app/core/sandbox_identity.py` y se aplica a Checkout Pro y a Checkout API. Actúa en `APP_ENV=staging` y `development`; producción no pasa por él.

Antes de crear cualquier operación, todo lo que pasa por `PaymentProfileRegistry.resolve(..., for_creation=True)` debe cumplir:

1. **Identidad fijada en código:** el par (vendedor, aplicación) del perfil está en `AUTHORIZED[producto]` y el ambiente financiero es `test`. Ninguna variable de entorno amplía esa lista.
2. **Titular efectivo del token:** `GET https://api.mercadopago.com/users/me`, el recurso que usa el SDK oficial, devuelve como `id` exactamente el vendedor fijado. Así se detecta un token de otra cuenta, aunque las variables de ID digan otra cosa.
3. **Aplicación confirmada por Mercado Pago en cada respuesta:**
   - órdenes: `integration_data.application_id` (ya existía);
   - preferencias: `client_id` (nuevo).

**Política fail-closed:** 503 "Identidad Sandbox de Mercado Pago no verificada" si:
- la identidad no está fijada;
- el ambiente es comercial;
- el titular no coincide;
- el proveedor falla, no responde, devuelve un error o una respuesta sin `id` válido.

Los fallos no se recuerdan. Las verificaciones exitosas se reutilizan 10 minutos por producto y huella del token. Los logs registran solo `product` y `reason`, nunca tokens ni IDs.

Las capacidades móviles solo anuncian en Staging los productos con identidad fijada.

| Producto | Identidad autorizada |
|---|---|
| Checkout API | Vendedor `3901701453`, aplicación `1207026765573677` (homologación V3.6.x) |
| Checkout Pro | **Ninguna todavía.** Hay que verificarla de forma independiente y fijarla por PR. Hasta entonces Checkout Pro no puede crear operaciones en Staging |

Para fijar la identidad de Checkout Pro:
1. En Mercado Pago Developers → Tus integraciones → aplicación Checkout Pro de prueba, anota el **Application ID**.
2. Inicia sesión con la **cuenta vendedora de prueba** dueña de esas credenciales y anota su **User ID**.
3. Abre un PR que agregue el par en `AUTHORIZED["CHECKOUT_PRO"]`.
4. Una vez desplegado, el guard confirma el vendedor contra `/users/me` y la aplicación en cada orden.

**Límite verificable:** Mercado Pago no ofrece un recurso documentado para confirmar la aplicación **antes** de crear una orden. Para Checkout API, la aplicación se valida en la respuesta de la orden, cuyo cobro ya ocurrió. El riesgo queda acotado porque el vendedor (titular del token) se verifica antes y debe ser la cuenta de prueba fijada.

## 3. Google OAuth en la demostración

Hoy Flutter oculta Google en el flavor `staging` (`login_screen.dart:270,287`, `register_screen.dart:365`: `if (!AppConfig.isStaging)`). Para habilitarlo de forma segura:

1. **Google Cloud** (proyecto de demostración o el mismo con clientes separados):
   - un cliente **Android** para `com.dulcegestion.mobile.staging` con la SHA-1 del keystore de demostración;
   - un cliente **Web**, cuyo ID es el `serverClientId` y la audiencia que valida el backend.
2. **Staging:**
   - `GOOGLE_CLIENT_IDS=["<web-demo>"]`;
   - `GOOGLE_PRESENTER_IDS=["<android-demo>"]`;
   - `GOOGLE_REQUIRE_NONCE=true`.
3. **Pantalla de consentimiento:** en modo *Testing*, registrar las cuentas de demostración como usuarios de prueba; o publicarla.
4. **Código, pendiente de autorización:** sustituir las tres condiciones por `AppConfig.isProduction || AppConfig.hasGoogleClientId`. Así Google solo aparece si la build recibe `--dart-define=GOOGLE_WEB_CLIENT_ID`. Revisar las pruebas de `test/unit/v323_bootstrap_test.dart` y `test/widgets/v2_premium_redesign_test.dart`.
5. La validación del token (firma, `aud`, `azp`, nonce y vigencia) no cambia: el backend ya la aplica igual en todos los ambientes.

## 4. APK de demostración (pendiente)

```
flutter build apk --release --flavor staging \
  --dart-define=APP_ENV=staging \
  --dart-define=API_BASE_URL=https://dulcegestion-staging-v365.onrender.com \
  [--dart-define=GOOGLE_WEB_CLIENT_ID=<web-demo>]
```

- Requiere un keystore **de demostración**, distinto del comercial, referenciado en `android/key.properties`. El archivo está fuera del repositorio.
- Sin `key.properties`, la APK sale sin firma y no se puede instalar.

## 5. Entregas a domicilio (OSRM)

`backend/app/modules/mobile/routing.py` calcula la distancia por carretera con la API de OSRM: `GET {OSRM_BASE_URL}/route/v1/driving/{lon,lat;lon,lat}`. Sin `OSRM_BASE_URL`, cotizar entrega devuelve 503 con "Enrutamiento no configurado. Selecciona recogida". La recogida en sucursal funciona sin OSRM.

Requisitos en Staging:

1. **`OSRM_BASE_URL`**, con una de estas opciones:
   - **(a)** Demostración ligera: el servidor público `https://router.project-osrm.org`. No tiene SLA, tiene límites de uso y es solo para pruebas.
   - **(b)** Recomendado: una instancia OSRM propia con el extracto de México. Por ejemplo, Docker `osrm/osrm-backend` con `mexico-latest.osm.pbf` de Geofabrik, publicada por HTTPS.
2. `ROUTING_TIMEOUT_SECONDS=3` (de 1 a 15).
3. Por sucursal, desde Angular (Administración → Sucursales → Reparto, `PUT /administracion/sucursales/{id}/reparto`):
   - `habilitada=true`;
   - `max_km`;
   - horarios;
   - tarifas por tramo de distancia;
   - `contra_entrega`, si aplica.
4. Las sucursales necesitan latitud y longitud.
5. Los domicilios de los clientes, registrados en Flutter, también necesitan coordenadas.

## 6. Habilitación comercial futura (credenciales del comprador)

Nada de esto está activo. Producción permanece aislada y no se modifican sus guards.

**Configuración** (Render de producción, con credenciales del comprador):
1. Las `MP_PRO_*` del comprador sustituyen, en un solo cambio, a las variables históricas `MERCADO_PAGO_*`.
2. `MP_NATIVE_*` de una aplicación Checkout API distinta, con su webhook *Order* hacia `https://<backend>/webhooks/mercado-pago/checkout-api`.
3. `MERCADO_PAGO_ENVIRONMENT=production` y `MERCADO_PAGO_HOMOLOGACION=false`.
4. Las URL de retorno al dominio comercial.
5. `MERCADO_PAGO_NATIVE_QA_RESTRICTED=true` con una lista de usuarios internos durante el primer cobro controlado.

**Homologación** (cuenta del comprador en Mercado Pago Developers):
1. Activar las credenciales de producción de ambas aplicaciones.
2. Hacer la medición de calidad de la integración.
3. Hacer un cobro real controlado y su reembolso.
4. Decidir sobre 3DS: con `MOBILE_VALIDATED=False`, los pagos que exijan desafío se rechazan de forma controlada.

**Código** (revisión y PR específicos, tras la homologación):
1. `backend/app/core/config.py`: `ANDROID_ORDERS_VALIDATED=True`. `CUSTOMERS_CARDS_VALIDATED=True` va en un PR posterior, solo si se ofrecen tarjetas guardadas.
2. `mobile/lib/features/checkout/presentation/screens/checkout_screen.dart:304`: hoy exige `AppConfig.isStaging` para la tarjeta nativa. Hay que permitir el flavor `production`, que sigue gobernado por las capacidades del backend.
3. `backend/app/modules/payments/three_ds.py`: `MOBILE_VALIDATED=True` solo tras homologar el desafío 3DS en Android.

**APK comercial:**
- keystore del comprador;
- cliente OAuth Android para `com.dulcegestion.mobile` con su SHA-1;
- build `--flavor production` con `APP_ENV=production` y `API_BASE_URL` del backend comercial.
