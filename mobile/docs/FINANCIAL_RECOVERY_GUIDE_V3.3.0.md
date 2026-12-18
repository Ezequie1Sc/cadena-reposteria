# Guía de recuperación financiera · 3.3.0+16

Implementa la tabla «Evidencia / Acción móvil» de `MOBILE_INTEGRATION_V3.6.3.md` y el contrato `FINANCIAL_RECOVERY_CONTRACT_V3.6.3.md` del backend.

## Pagos nativos

| Evidencia | Comportamiento 3.3.0 |
|---|---|
| Reinicio, desconexión o POST sin respuesta | El journal ya contiene K y el contexto. Se marca `uncertain` y se recupera con `GET …/pagos-nativos/recuperacion` usando K. Nunca se repite la creación. |
| `CONSULTAR` | Hasta tres consultas por ejecución, a los 2 y 4 s. Después se ofrece consulta manual. |
| `CHALLENGE_PENDIENTE` | Se muestra «Verificación bancaria pendiente». Ver la guía 3DS. |
| Recuperación `404` con contexto persistido | Se muestra «Operación por verificar» con la acción «Verificar intento anterior». |
| Recuperación `409` | Revisión: se bloquea el cobro y se consulta. |
| Resolución `200 CERRADA_SIN_ENVIO` | Se cotejan clave, contexto, acción, `puede_reintentar=true`, pedido, MXN e importe. Si todo coincide, se pide consentimiento explícito. |
| Resolución `429`, `5xx`, `503` o desconexión | Se conserva K. Solo se puede repetir la resolución. |
| Resolución `403`, `404`, `409` o `422` | Revisión. |
| Consentimiento aceptado | Se repite la resolución (es idempotente), se obtiene el contexto (debe coincidir), se hace una captura nueva y un reemplazo atómico por K2 con `previousIdempotencyKey=K`, y luego `POST` con K2. |
| Consentimiento rechazado | Nada cambia. Se informa que no hubo cargo. |
| Referencia 3.2.3 sin contexto | Aislada. Nunca se completa con el perfil actual. |
| `401` | Iniciar sesión en la misma cuenta. El journal se conserva. |

## Altas de tarjeta

| Evidencia | Comportamiento |
|---|---|
| `CONFIRMADA` con tarjeta válida | Cierra la intención y actualiza la cartera. |
| `ELIMINADA` | Finaliza sin tarjeta y no la registra de nuevo automáticamente. |
| `SIN_ENVIO_TARJETA` | Finaliza sin tarjeta. Una nueva alta requiere consentimiento, token y UUID nuevos. Nunca se traduce a `CERRADA_SIN_ENVIO`. |
| `INCIERTA` / `REVISION` | Revisión. La cartera muestra «Alta en conciliación». |
| `404` con contexto | Se ofrece «Verificar registro anterior» (REC-01 de alta con `pedido_id`, `importe` y `moneda` nulos). |

## Reglas que nunca cambian

- No se crea un UUID nuevo para un resultado desconocido.
- No se decide con el texto de `detail`.
- Ninguna pantalla ofrece «pagar de nuevo» mientras exista una intención pendiente, salvo con la evidencia de reintento del servidor o un REC-01 cotejado más consentimiento.
