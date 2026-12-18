# Protocolo de homologación física Android · 3DS y recuperación · 3.3.0+16

> Ningún paso de este protocolo está autorizado todavía. Requiere aprobación expresa del propietario, la ventana de laboratorio del backend (cambio de código revisado, no una variable de entorno) y credenciales QA. Detenerse ante cualquier discrepancia de identidad, firma, reserva o efectos comerciales.

## Requisitos previos (backend)

1. `MOBILE_VALIDATED=False` en el código. Excepción de laboratorio según «Homologación física propuesta» de `FLUTTER_V3.2.5_BACKEND_V3.6.5.md`:
   - Solo en Staging.
   - Ambiente financiero `test` y perfil nativo exacto.
   - Restricción QA activa con lista 3DS no vacía.
   - Interruptor apagado por defecto.
   - Ventana UTC de dos horas como máximo.
   - Rechazo en Production al arrancar.
2. Antes de abrir la ventana, verificar que se deniega el acceso en Production, para un usuario ajeno, con lista vacía, con perfil incorrecto y con ventana vencida, tanto en capacidades como en `POST …/3ds`.
3. Resolver primero la discrepancia HMAC del webhook nativo, que es independiente de la app.

## Dispositivo

- Android físico con WebView del sistema actualizado, sin root y sin depuración USB activa durante las pruebas de captura.
- APK `app-staging-debug.apk` 3.3.0+16 con el SHA-256 registrado en `BUILD_AND_INSTALLATION_V3.3.0.md`. Solo cuentas de la lista QA.

## Casos

| # | Caso | Resultado esperado |
|---|---|---|
| H-01 | `NO_DISPONIBLE` (antes de la ventana) | Pago nativo sin botón de verificación. Un `CHALLENGE_PENDIENTE` muestra «Verificación bancaria pendiente» y nunca ofrece pagar otra vez. |
| H-02 | Alta de tarjeta en Sandbox | 200 con `X-Financial-Context`. La tarjeta aparece en la cartera. |
| H-03 | Aislamiento sintético | Con datos sintéticos: un iframe de otro origen queda bloqueado por la CSP, una recarga no reutiliza el HTML (404 local), no hay contenido desde caché sin conexión y ninguna redirección recibe el Bearer. |
| H-04 | `APRO-CHOK` | Se presenta el desafío. Tras «Confirmar» y cerrar, la consulta llega a `processed`/`accredited` y la app muestra éxito solo cuando hay `APROBADO` + `CONFIRMADO`. Un único ticket. |
| H-05 | `OTHE-CHNO` | La consulta muestra un rechazo coherente con `failed`. El reintento solo se permite con `puede_reintentar=true`. |
| H-06 | Cerrar sin completar | Solo consulta. Sigue pendiente y se puede reabrir mientras la reserva esté `ACTIVA`. |
| H-07 | Vencimiento | Al llegar a `X-3DS-Expires-At` la vista se cierra y la app no lo interpreta como rechazo. |
| H-08 | Pérdida de red dentro del desafío | Sin cobro duplicado. Al volver la red, la consulta con K. |
| H-09 | Matar la app con el desafío abierto | Al reabrir: recuperación con K y la misma pantalla de verificación pendiente. |
| H-10 | Cambio de cuenta | El journal queda aislado y otra cuenta no ve ni continúa la operación. |
| H-11 | Captura de pantalla | Bloqueada (`FLAG_SECURE`). |
| H-12 | Origen efectivo y CSP | Verificar en el dispositivo que el documento principal muestra `3ds-challenge.dulcegestion.invalid` y que se aplica la CSP. No capturar el HTML ni la URL real. |
| H-13 | REC-01 de pago | Con red cortada antes del envío: «Verificar intento anterior», cierre `CERRADA_SIN_ENVIO`, consentimiento y un único pago nuevo. |
| H-14 | Conteos comerciales | Por pedido: venta, pago, ticket, movimientos y stock antes y después. Un desafío pendiente no acredita ni emite ticket. |

## Evidencia

Registrar solo resultados booleanos, códigos HTTP y estados. Nunca guardar tokens, HTML, la URL del desafío, firmas ni datos de tarjeta. Al terminar, apagar el interruptor, retirar la lista y comprobar `NO_DISPONIBLE` y `503`.

## Criterio de salida

Todos los casos H-01 a H-14 aprobados en al menos un dispositivo físico, con evidencia revisada. Solo entonces puede proponerse en el backend la revisión permanente de `MOBILE_VALIDATED`. La app no se declara homologada sin esa evidencia.
