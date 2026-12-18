# Informe Técnico — DulceGestión Mobile V3.2.1+10 (Native Payments & Digital Wallet Integration)

**Autor:** Orlando Ezequiel Salazar Cruz
**Versión anterior:** `3.2.0+9`
**Versión nueva:** `3.2.1+10`
**Backend objetivo:** FastAPI `V3.6.0` (`https://cadena-reposteria.onrender.com`, commit `54a692d`)

## 1. Respaldo Previo Obligatorio (Externo al Directorio)
- **Ubicación:** `C:\Users\EZEQUIEL SALAZAR\Downloads\DulceGestion-Mobile-Flutter-V3.1.0\respaldo-pre-V3.2.1.zip`
- **Archivos:** `409` (`12,806,084 bytes`)
- **SHA-256:** `467EE98027246D4DF24006B7D968D05B3DF5424C995FE36D64E901F85A8E446D`

## 2. Contrato Real V3.6.0 Integrado
Se conectó `ApiPaymentGatewayAdapter` (`lib/features/payments/data/repositories/native_payment_repository.dart`) contra las 7 rutas reales verificadas en OpenAPI V3.6.0:
- `GET /movil/pagos/capacidades` (`PaymentCapabilities`)
- `POST /movil/pedidos/{oid}/pagos-nativos` (`CardPayment` -> `NativePayment`)
- `GET /movil/pedidos/{oid}/pagos-nativos/{pid}` (`NativePayment`)
- `GET /movil/cartera/tarjetas` (`List<SavedCard>`)
- `POST /movil/cartera/tarjetas` (`CardEnrollment` -> `SavedCard`)
- `PUT /movil/cartera/tarjetas/{card_id}/predeterminada`
- `DELETE /movil/cartera/tarjetas/{card_id}`

> El webhook `/webhooks/mercado-pago/checkout-api` nunca es invocado por Flutter.

## 3. Arquitectura Android Modular
- Se extrajo el canal `dulcegestion/native_payment` de `MainActivity.kt` hacia `NativePaymentChannelHandler.kt` (`FLAG_SECURE` + `getCapabilities`).
- `dulcegestion/google_auth` (Android Credential Manager + `nonce`) y `dulcegestion/checkout` (Checkout Pro) permanecen intactos.
- El SDK nativo Mercado Pago Core Methods (`sdk-android-bom:1.0.4`) permanece pendiente de homologación externa y descarga/compilación con `MP_PUBLIC_KEY` oficial; la app consulta dinámicamente `GET /movil/pagos/capacidades` y nunca fuerza pagos nativos localmente.

## 4. Clasificación Explícita de Estado
- **IMPLEMENTADO LOCALMENTE:** Modelos V3.6.0, `ApiPaymentGatewayAdapter`, `NativePaymentChannelHandler.kt`, UI de cartera/tarjetas, bloqueo seguro ante timeout sin `pid`, manejo de `ELIMINACION_INCIERTA`.
- **VALIDADO CON PRUEBAS AUTOMATIZADAS:** `152 / 152` pruebas aprobadas (`147` base + `5` nuevas de contrato V3.6.0 y recuperación), `flutter analyze` con `0 issues`.
- **VALIDADO CON SDK REAL:** Pendiente (requiere homologación externa con Mercado Pago México Android SDK `core-methods` y sandbox).
- **PENDIENTE DE HOMOLOGACIÓN EXTERNA:** Pagos nativos con tarjeta, registro de tarjetas en Mercado Pago, 3DS 2.0 Android (`autenticacion_adicional: NO_DISPONIBLE`).
- **DESHABILITADO EN PRODUCCIÓN:** Pagos nativos y 3DS (controlados dinámicamente por `GET /movil/pagos/capacidades`). Checkout Pro y Google Sign-In permanecen operativos.
