# DulceGestión Mobile V3.2.4+13 — Notas de versión

**Autor:** Orlando Ezequiel Salazar Cruz  
**Versión móvil:** `3.2.4+13`  
**Backend compatible:** FastAPI `V3.6.3`  
**Fecha:** 2026-12-12  

---

## 1. Cambios implementados

### Contrato Backend V3.6.3
- **Contexto financiero:** `GET /movil/pagos/contexto` (`ApiEndpoints.mobilePaymentContext`) modelado con `FinancialContextResponse` (`contexto` de 64 caracteres hexadecimales).
- **Resolución de pago nativo:** `POST /movil/pedidos/{oid}/pagos-nativos/resolucion` (`ApiEndpoints.mobileNativePaymentResolution`) con encabezados `Idempotency-Key` (UUID) y `X-Financial-Context` (64 hex), modelado con `FinancialResolutionResponse`.
- **Resolución de alta de tarjeta:** `POST /movil/cartera/tarjetas/resolucion` (`ApiEndpoints.mobileWalletCardResolution`) con los mismos encabezados de idempotencia y contexto.

### Recuperación financiera REC-01
- `FinancialRecoveryEntry` conserva `schemaVersion = 1` (compatible con la cuarentena de esquemas futuros) e incorpora los campos opcionales `financialContext` y `previousIdempotencyKey`.
- `FinancialRecoveryJournal.replaceAtomicallyAfterConsent(...)` exige consentimiento explícito del usuario (`explicitUserConsent == true`), exige entrada existente en estado `uncertain` o `revision`, reemplaza atómicamente el UUID de idempotencia conservando la referencia histórica (`previousIdempotencyKey`) y nunca persiste tokens de tarjeta.
- Ante respuestas ambiguas, timeouts o `404`, se mantienen bloqueados los nuevos cobros sobre la operación afectada.

### Compatibilidad y aislamiento
- Se conservan el aislamiento `staging` (`com.dulcegestion.mobile.staging`, *DulceGestión QA*) vs. `production` (`com.dulcegestion.mobile`, *DulceGestión*), Checkout Pro, SPEI, efectivo, Google OAuth mediante Android Credential Manager y la identidad visual actual.
- Los pagos nativos permanecen deshabilitados en Production y sujetos exclusivamente a `GET /movil/pagos/capacidades`.

---

## 2. Validación ejecutada

- `flutter analyze --no-pub`: **0 incidencias** (`No issues found!`).
- `flutter test --no-pub -r compact`: **197/197 pruebas aprobadas** (incluye `test/unit/v324_financial_context_and_rec01_test.dart`).
- Compilación Staging Debug: `app-staging-debug.apk`
  - Package: `com.dulcegestion.mobile.staging`
  - Version: `3.2.4` (`versionCode: 13`)
  - Label: `DulceGestión QA`
  - Tamaño: `216,638,748` bytes
  - SHA-256: `FBBFDFDF70EF117F193E2627437D968C4460C38150001FC094250F7B719EF9E9`

---

## 3. Pendientes reales (requieren validación física y externa)

- **SDK-01 / MP-ENV-01:** Validación en dispositivo físico Android contra Staging (`https://dulcegestion-staging.onrender.com`) con credenciales QA autorizadas y tarjetas de prueba oficiales de Mercado Pago Sandbox (tokenización real, registro de tarjeta, pago nativo y recepción de webhooks).
- **3D Secure (`autenticacion_adicional`):** Actualmente reportado como `NO_DISPONIBLE` por el backend; no habilitado en producción.
- **Homologación financiera:** Esta versión no certifica homologación financiera externa hasta completar las pruebas físicas en Staging y la validación posterior del backend.
