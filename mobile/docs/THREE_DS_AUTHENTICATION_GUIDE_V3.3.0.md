# Autenticación bancaria 3DS 2.0 · 3.3.0+16

> **Estado: implementada y NO homologada.** Mercado Pago no documenta un mecanismo para Android ni WebView. El backend mantiene `MOBILE_VALIDATED=False`, así que `autenticacion_adicional` es `NO_DISPONIBLE` y `POST …/3ds` responde `503`. Mientras sea así, la app nunca solicita ni presenta el desafío.

## Fuentes verificadas

**Mercado Pago, [Integrar 3DS en Checkout API Orders](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/payment-management/integrate-3ds).** Texto literal descargado el 2026-12-17:

- «Si el Challenge es necesario, la order devuelve action_required / pending_challenge y la URL está disponible en payment_method.transaction_security.url».
- «Para mostrar el Challenge, crea un iframe utilizando la URL retornada en transactions.payments[i].payment_method.transaction_security.url. Este iframe debe incorporarse en la página de checkout, permitiendo que el comprador realice la autenticación sin salir del flujo».
- «Cuando el Challenge se inicia, en el momento en que se crea la URL, el comprador tiene 40 minutos para completarlo. Si no se completa en este período, el banco rechazará la transacción y Mercado Pago considerará el pago expirado».
- «La actualización del estado no es inmediata y puede tardar algunos instantes».
- Tabla de estados: `failed` / `cc_rejected_3ds_challenge`, «Transacción rechazada debido a falla en el Challenge», y `canceled` / `expired`. **`3ds_challenge_failed` no aparece en la página.**
- El ejemplo web usa `window.addEventListener("message", …)` con `e.data.status === "COMPLETE"` (comentario «Challenge concluido») y después consulta la order.
- La página no menciona Android, WebView ni SDK móvil. La URL de ejemplo usa `www.mercadopago.com.ar`.

**Backend.** `FLUTTER_V3.2.5_BACKEND_V3.6.5.md` (contrato móvil), `three_ds.py` y `native_routes.py` en `4b17c3e`.

## Flujo implementado

1. La recuperación con K devuelve `CHALLENGE_PENDIENTE` y la app muestra «Verificación bancaria pendiente». No hay captura ni POST de pago.
2. Se ofrece «Completar verificación bancaria» solo si se cumplen todas estas condiciones:
   - Flavor `staging`.
   - `pagos_nativos` y `public_key` presentes.
   - `autenticacion_adicional == "3DS_2_0"` exacto.
   - El puente nativo informa `threeDsSupported`.
   - Hay un `pago_id` persistido.
3. Al pulsar, se recupera de nuevo con K. Se exige `isChallengePending`, el mismo `pago_id`, reserva `ACTIVA` e importe idéntico.
4. `POST /movil/pedidos/{oid}/pagos-nativos/{pid}/3ds` sin cuerpo, con K, por el cliente Dio autenticado:
   - `OriginGuard` fija el origen exacto, exige HTTPS y bloquea redirecciones.
   - Se piden bytes sin caché.
   - El Bearer nunca sale de esa petición.
5. La respuesta se clasifica en `ThreeDsChallengePage.classify` antes de tocar el cuerpo:
   - **200:** se exige `text/html` (con charset `utf-8` si viene), `no-store`, `Referrer-Policy: no-referrer`, `nosniff`, CSP exacta (`default-src`, `frame-ancestors`, `base-uri` y `form-action` en `'none'`, y `frame-src https://www.mercadopago.com.mx`), un único valor por encabezado y `X-3DS-Expires-At` ISO 8601 con zona en el futuro. El cuerpo debe ser UTF-8 válido, de 16 KiB como máximo, con un único iframe HTTPS a `www.mercadopago.com.mx` y sin scripts.
   - **204:** releer el estado.
   - **401:** iniciar sesión.
   - **403/404:** no continuar.
   - **409:** releer.
   - **422:** solicitud inválida.
   - **429:** esperar.
   - **500, 503, código desconocido o protecciones ausentes:** no verificable; se conserva K.
6. Una página válida se entrega a `ThreeDsChallengeActivity` por el canal nativo. Solo viajan el HTML, los cinco encabezados de protección y el vencimiento.
7. Cualquier cierre (Cerrar, Atrás, vencimiento, fallo o recreación) devuelve un resultado que **solo dispara una consulta con K**. La pantalla muestra lo que diga el servidor.

## Vista Android (`ThreeDsChallengeActivity`)

- El HTML vive solo en memoria: un mapa de sesión con identificador opaco, nunca en extras del Intent. Se descarta al servirlo, al vencer o al cerrar.
- La navegación principal va a `https://3ds-challenge.dulcegestion.invalid/<uuid>`. `shouldInterceptRequest` entrega una única vez un `WebResourceResponse` 200 `text/html` UTF-8 con los encabezados originales. Cualquier otra petición a ese host recibe 404 local. `.invalid` nunca resuelve, así que si falla la interceptación no hay salida a la red. No se usa `loadData`, `loadDataWithBaseURL` ni `loadHtmlString`.
- **Bloqueos:**
  - Navegación principal posterior.
  - Ventanas emergentes.
  - Contenido mixto.
  - Acceso a archivos y contenido.
  - Errores TLS (`handler.cancel()`).
  - Depuración (`setWebContentsDebuggingEnabled(false)`).
  - Capturas de pantalla (`FLAG_SECURE`).
  - Recientes (`excludeFromRecents`).
  - Interfaces JavaScript nativas (no se añade ninguna).
- JavaScript está activo porque el iframe bancario lo requiere. El documento principal no tiene scripts y su CSP los prohíbe.
- **Perfil efímero:** las cookies y `WebStorage` se borran al abrir y al cerrar. La vista se destruye al terminar. DOM storage y bases de datos web están desactivados.
- El vencimiento (`X-3DS-Expires-At`) cierra la vista. Recrear la Activity o la muerte del proceso nunca reutiliza el HTML.

## Bloqueos y riesgos documentados

| Tema | Estado |
|---|---|
| Mecanismo oficial Android/WebView | No documentado por Mercado Pago. La vista sigue el contrato del backend y requiere homologación física. |
| Origen contenedor `.invalid` | El contrato pide un «origen HTTPS exclusivo controlado por el equipo». No hay dominio del equipo verificado. Antes de homologar hay que confirmar con un `APRO-CHOK` que la página bancaria acepta ser incrustada desde ese origen o sustituirlo por un dominio propio. |
| Host `.com.ar` en el ejemplo oficial | Backend y app aceptan solo `www.mercadopago.com.mx`. Si el perfil real devuelve otro host, el backend responde 503 y la app nunca renderiza. Verificar en la homologación. |
| DOM storage desactivado | Puede ser necesario para la página bancaria. Activarlo requiere evidencia y una revisión de aislamiento. |
| Cookies de terceros | Activadas solo en esta vista y eliminadas al abrir y al cerrar. |
| Evento `COMPLETE` | La CSP del documento principal impide escuchar `message`. El usuario cierra la vista manualmente y luego se consulta. |
| Cancelación anticipada | La documentación la menciona, pero no hay contrato móvil. No se implementa. |
