# Informe de seguridad · 3.3.0+16

## Controles nuevos o reforzados

| Control | Implementación | Evidencia |
|---|---|---|
| Contexto financiero en altas | `X-Financial-Context` en `POST /movil/cartera/tarjetas`, persistido antes del envío | `v330_secure_payment_contract_test`: «El alta envía X-Financial-Context…» y mutación detectada |
| `financialGeneration` uniforme | Pagos, altas, recuperaciones, resoluciones y `POST …/3ds` usan las mismas opciones | Pruebas de resolución y 3DS verifican `extra['financialGeneration']` |
| Resoluciones sin valores por omisión | Un campo ausente nunca se interpreta como cierre | «Resolución sin {campo}…» (4 casos) |
| Cotejo REC-01 | Clave, contexto, pedido, MXN e importe; en altas, campos comerciales nulos | 4 casos de pago y 1 de alta |
| Reemplazo de UUID | Solo con consentimiento, UUID v4, mismo contexto, entrada no resuelta y clave no duplicada | Grupo «Journal REC-01» |
| Literal 3DS exacto | Solo `3DS_2_0`; valores desconocidos bloquean el pago nativo | «Valor de autenticación fuera del contrato…» |
| 3DS sin vista segura | La captura se bloquea antes del POST | «3DS_2_0 sin vista segura…» y mutación detectada |
| Clasificación del HTML 3DS | MIME, charset, no-store, no-referrer, nosniff, CSP exacta, encabezados únicos, vigencia, UTF-8, tamaño, iframe único, sin scripts | 26 casos en «Clasificación estricta del POST 3ds» |
| Bearer fuera de la vista | El POST se hace en Dio con `OriginGuard`; la Activity recibe HTML y 5 encabezados filtrados | Revisión de código: `stage()` filtra por lista blanca exacta |
| Vista aislada | Origen sintético `.invalid`, un solo uso, 404 local, sin navegación principal, sin ventanas, TLS estricto, sin depuración, `FLAG_SECURE`, cookies y almacenamiento borrados | Revisión de código. Validación física pendiente (H-03, H-11 y H-12) |
| Aislamiento por flavor | `presentThreeDsChallenge` y `threeDsSupported` solo en `staging`; Production rechaza la captura | Prueba «Production nunca presenta el desafío» y APK Production compilado |
| Datos en reposo | El journal nunca contiene token, HTML ni URL de Mercado Pago | «El journal nunca persiste tokens ni HTML de desafío» |

## Auditoría de secretos

- Gitleaks no está instalado en el equipo y no se instaló. Se usó una búsqueda equivalente sobre los 328 archivos versionables con estos patrones: `APP_USR-…`, `TEST-<dígitos>`, AWS `AKIA…`, Google `AIza…`, claves privadas PEM, `ghp_…`, `sk_live_`/`sk_test_`, `xox[bp]-`, JWT y asignaciones de `password`, `secret`, `storePassword` y `keyPassword`.
- Resultado: sin coincidencias. `android/key.properties.example` solo contiene marcadores `REEMPLAZAR_…`.
- No existen `key.properties`, `*.jks`, `*.keystore`, `.env*` ni `google-services.json` en el árbol.
- `.gitignore` excluye además `*.p12`, `*.pem`, `*.key`, `*.apk`, `*.aab`, `*.zip`, `*.tar.gz`, `*.bak` y `.work/`.

## Riesgos residuales

1. La vista 3DS no está validada físicamente ni respaldada por documentación de Mercado Pago para Android (ver la guía 3DS).
2. El origen sintético `.invalid` no es un dominio controlado por el equipo, como pide el contrato. Hay que confirmarlo o sustituirlo antes de homologar.
3. JavaScript activo en la WebView (necesario para el iframe bancario). Se mitiga con la CSP del documento principal y sin interfaces nativas.
4. Las cookies del `CookieManager` son globales del proceso. La app no tiene otras WebViews (Checkout Pro usa Custom Tabs).
5. El HMAC del webhook nativo sigue pendiente en el backend.

## Estabilización previa a homologación

- **Condición de carrera de cookies (corregida):** `removeAllCookies(null)` es asíncrono y `loadUrl` se ejecutaba de inmediato. Si un cierre anterior se interrumpía por la muerte del proceso, una cookie previa podía llegar al iframe. Ahora la carga espera el callback de borrado, más `flush()`, y se descarta si la vista ya se cerró. El borrado al cerrar sigue siendo asíncrono y lo cubre el borrado obligatorio al abrir.
- **Retroceso predictivo (corregido):** se pasa de `onBackPressed` a `OnBackInvokedCallback` en API 33+.
- **Advertencia pendiente, severidad media, preexistente:** `DataExtractionRules`. `allowBackup="false"` no excluye la transferencia entre dispositivos en Android 12+ sin `dataExtractionRules`. El journal en `flutter_secure_storage` depende del Keystore y no es legible en otro equipo. Se recomienda declarar `dataExtractionRules` en una versión posterior.
