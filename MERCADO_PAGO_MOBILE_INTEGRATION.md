# Integración de Mercado Pago Checkout Pro — DulceGestión Mobile V3.1.0

## 1. Diagnóstico Forense del Fallo en V3.0.2

En las pruebas físicas de V3.0.2 (`image_7f0141.png`, `image_7f0149.png`), al seleccionar Mercado Pago la aplicación nunca abría el navegador y saltaba a **«Verificando el pago → Pago sin confirmar»** sin siquiera mostrar el botón «Abrir Mercado Pago».

**Causas raíz identificadas en el código de V3.0.2:**
1. **Rechazo de URLs de Sandbox**: Tanto `HostedAttempt.authorizedUrl()` (`commercial_payment.dart`) como `MainActivity.kt` restringían el host únicamente a `{"www.mercadopago.com.mx", "www.mercadopago.com"}`. Cuando el backend devolvía una URL de sandbox (`https://sandbox.mercadopago.com.mx/checkout/v1/redirect?...` o `sandbox.mercadopago.com`), `authorizedUrl()` devolvía `null`, haciendo `canOpen == false`.
2. **Caída silenciosa sin estado de error de lanzamiento**: Cuando `canOpen` era `false` o el canal nativo devolvía un error, `PurchaseScreen` no mostraba un estado de fallo de apertura y terminaba en `FinancialState.pending` («Pago sin confirmar»).
3. **Visibilidad de paquetes en Android 11+ (API 30+)**: `AndroidManifest.xml` carecía de `<queries>` para `https` (`CATEGORY_BROWSABLE`) y `android.support.customtabs.action.CustomTabsService`.

## 2. Solución Implementada en V3.1.0

- **Lista estricta de hosts HTTPS oficiales** (sin coincidencia débil por subcadena):
  - `www.mercadopago.com.mx`, `www.mercadopago.com`
  - `mercadopago.com.mx`, `mercadopago.com`
  - `sandbox.mercadopago.com.mx`, `sandbox.mercadopago.com`
  - Rechaza `http://`, credenciales en URL (`user@host`), puertos personalizados y dominios falsificados (`www.mercadopago.com.mx.evil.com`).
- **Apertura nativa con Android Custom Tabs + fallback**: `MainActivity.kt` abre la URL con `CustomTabsIntent` (barra `#6D0D1A`) y, si Custom Tabs no está disponible, utiliza `Intent(Intent.ACTION_VIEW, uri)` verificando `resolveActivity(packageManager)`. Devuelve resultado real (`launched: true/false`, `mode`, `errorCode`).
- **Estado dedicado de recuperación (`FinancialState.launchFailed`)**: Si la URL falta o no puede abrirse el navegador, se muestra «No pudimos abrir Mercado Pago» con botones claros («Intentar abrir Mercado Pago», «Volver a consultar», «Ver mi pedido»).
- **Diagnóstico sanitizado (`PaymentDiagnostics`)**: En modo debug registra etapa, `orderId`, `pagoId`, código HTTP, presencia/host de `checkout_url`, modo de lanzamiento y estado financiero, **sin registrar tokens ni cabeceras `Authorization`**.
- **Descubrimiento independiente de `/pagos/metodos`**: `CheckoutScreen` cotiza directamente `MERCADO_PAGO` contra `POST /movil/cotizaciones` y nunca depende de `GET /pagos/metodos` (exclusivo para pagos manuales).

## 3. Regla de Oro Financiera

La pantalla verde **«¡Pago exitoso!»** solo se activa cuando **tanto** `GET /movil/pedidos/{oid}/checkout-pro` (`estado == APROBADO && estado_checkout == APROBADO`) **como** `GET /movil/pedidos/{oid}` (`estado_pago == APROBADO`) confirman la aprobación real.
