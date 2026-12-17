# Compatibilidad Oficial — Mercado Pago México Android SDK (V3.2.0)

## Evaluación Oficial Realizada
- **SDK Oficial Android:** `com.mercadopago.android.sdk:sdk-android-bom` + `com.mercadopago.android.sdk:core-methods` (repositorio `https://artifacts.mercadolibre.com/repository/android-releases`).
- **Requisitos Android:** `minSdk >= 23` (DulceGestión ya usa `minSdk = maxOf(flutter.minSdkVersion, 23)`), Kotlin `2.0+`, Jetpack Compose BoM `2024.12.01+` para campos seguros (PCI DSS).
- **Inicialización:** `MercadoPagoSDK.initialize(context, publicKey, countryCode = "MX")`.
- **Tokenización:** `coreMethods.createCardToken(...)` devuelve un `cardTokenId` de un solo uso que se envía al backend FastAPI V3.6.0.
- **3D Secure 2.0 (México):** `three_d_secure_mode: "optional"` y `capture: true` en el backend; challenge oficial manejado sin simular pantallas bancarias.
- **Checkout Pro:** Se conserva como alternativa oficial y activa en producción (`www.mercadopago.com.mx` y `www.mercadopago.com`).
- **Estado actual:** La dependencia nativa `core-methods` no se activa en producción hasta publicar Backend V3.6.0 y `MP_PUBLIC_KEY` oficial.
