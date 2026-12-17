# Arquitectura financiera · DulceGestión Mobile 3.3.0+16

**Backend:** FastAPI contrato OpenAPI 3.6.5, verificado contra `4b17c3e` (PR #46). Entre 3.6.5 y `4b17c3e` solo cambiaron diagnósticos HMAC y mantenimiento; las rutas `/movil` no cambiaron.
**Alcance:** pagos nativos con tarjeta y cartera digital en el flavor `staging`. Production conserva Checkout Pro, SPEI y efectivo, sin captura nativa.

## Capas

| Capa | Archivo | Responsabilidad |
|---|---|---|
| Contrato HTTP | `lib/features/payments/data/repositories/native_payment_repository.dart` | Encabezados `Idempotency-Key`, `X-Financial-Context` y `financialGeneration` en toda operación financiera. Clasifica el `POST …/3ds`. |
| Modelos | `lib/features/payments/domain/entities/saved_card.dart`, `three_ds_challenge.dart` | Esquemas OpenAPI 3.6.5 sin valores por omisión que puedan acreditar o cerrar operaciones. |
| Coordinación | `lib/features/payments/data/financial_coordinator.dart` | Exclusión por cuenta y pedido, journal antes del POST, recuperación, REC-01 y 3DS. |
| Journal | `lib/features/payments/data/financial_recovery_journal.dart` | Registro cifrado (`schemaVersion 1`) aislado por ambiente, API y cuenta. Nunca guarda token, PAN, CVV ni HTML. |
| Puente nativo | `payment_gateway_adapter.dart` ↔ `NativePaymentChannelHandler.kt` | Canal `dulcegestion/native_payment`: captura PCI, `FLAG_SECURE` y desafío 3DS. |
| Vista 3DS | `android/.../ThreeDsChallengeActivity.kt` | WebView aislada con documento sintético de un solo uso. |
| Presentación | `purchase_screen.dart`, `add_card_screen.dart`, `checkout_screen.dart` | Estados visibles y consentimiento. Nunca ofrecen un segundo cobro con una operación pendiente. |

## Invariantes

1. **Una intención, un UUID.** Cada intención financiera recibe un UUID v4 que se persiste con el contexto antes del POST. La app nunca genera otro UUID para una operación de resultado desconocido.
2. **Contexto obligatorio.** `GET /movil/pagos/contexto` antes de cada intención. Se envía en pagos, altas y resoluciones. El perfil Sandbox responde `409` sin él.
3. **Reemplazo solo con evidencia y consentimiento.** Un UUID se sustituye únicamente en dos casos:
   - Rechazo o cancelación con `puede_reintentar=true`, pedido `PENDIENTE` y reserva `ACTIVA`.
   - Cierre REC-01 `CERRADA_SIN_ENVIO` cotejado campo a campo, más consentimiento explícito del usuario.

   El reemplazo es atómico, conserva `previousIdempotencyKey` y exige el mismo contexto.
4. **Éxito solo por el servidor.** `APROBADO` + `CONFIRMADO` + `APLICADA` + `FINALIZAR` + incertidumbre falsa + importe idéntico. Ni el navegador ni el desafío 3DS acreditan un pago.
5. **Exclusión.** Un candado por `ambiente.cuenta.pedido` impide operaciones concurrentes. Un segundo intento simultáneo falla con `Operación en curso`.
6. **Sesión.** `financialGeneration` invalida una petición si la sesión cambió (otra cuenta o cierre de sesión). `check()` corta el flujo si el proveedor se recreó.

## Máquina de resultados (`PaymentOutcome`)

| Resultado | Evidencia | Acción permitida |
|---|---|---|
| `approved` | Recuperación con todos los campos de éxito | Limpiar el carrito correspondiente y cerrar el journal |
| `challengePending` | `estado_intento=CHALLENGE_PENDIENTE`, `REVISION`, incertidumbre falsa | Consultar y, si 3DS está habilitado, presentar el desafío |
| `resolutionAvailable` | Recuperación `404` con contexto persistido | Solicitar resolución REC-01 con K y contexto |
| `consentRequired` | Resolución `CERRADA_SIN_ENVIO` cotejada | Pedir consentimiento para un intento nuevo |
| `retry` | `RECHAZADO`/`CANCELADO` con `puede_reintentar` | Nueva captura tras confirmación del usuario |
| `review` | `409`, datos contradictorios, contexto distinto o referencia 3.2.3 sin contexto | Bloquear el cobro y consultar o escalar |
| `cancelled` / `ready` | Captura cancelada o sin confirmación | Nada se envió |

## Alta de tarjetas (`EnrollmentOutcome`)

`saved`, `cancelled`, `notSent` (`SIN_ENVIO_TARJETA`), `deleted` (`ELIMINADA`), `resolutionAvailable` (404) y `consentRequired` (REC-01 cotejado con `pedido_id`, `importe` y `moneda` nulos). `INCIERTA` mantiene la intención en revisión.

## Compatibilidad

- Los journals 3.2.x se leen sin migración. Una referencia 3.2.3 sin contexto nunca se completa con el perfil del día: ante `404` pasa a `review`.
- Una versión anterior que lea un journal 3.3.0 encuentra el mismo esquema (`schemaVersion 1` y los mismos estados).
