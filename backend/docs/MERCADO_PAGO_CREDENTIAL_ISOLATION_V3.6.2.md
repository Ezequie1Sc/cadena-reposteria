# Aislamiento de Credenciales y Precedencia — V3.6.2

## Precedencia determinista

### Checkout Pro (`CHECKOUT_PRO`)
1. Si existe cualquier variable `MP_PRO_*`, se exige el conjunto completo (`MP_PRO_ACCESS_TOKEN`, `MP_PRO_APPLICATION_ID`, `MP_PRO_COLLECTOR_ID`, `MP_PRO_WEBHOOK_SECRET`; `MP_PRO_PUBLIC_KEY` es opcional). Mezclar parcialmente `MP_PRO_*` con `MERCADO_PAGO_*` se rechaza como configuración `INCOMPATIBLE`.
2. Si no existe ninguna variable `MP_PRO_*`, se resuelve desde las variables históricas `MERCADO_PAGO_*` para mantener compatibilidad sin interrupciones durante la transición.

### Checkout API (`CHECKOUT_API`)
- Utiliza **exclusivamente** `MP_NATIVE_*` (`MP_NATIVE_ACCESS_TOKEN`, `MP_NATIVE_PUBLIC_KEY`, `MP_NATIVE_APPLICATION_ID`, `MP_NATIVE_COLLECTOR_ID`, `MP_NATIVE_WEBHOOK_SECRET`).
- **Cero herencia** desde `MP_PRO_*` ni desde `MERCADO_PAGO_*`.
- Si `MP_NATIVE_*` está ausente o incompleto, Checkout Pro y el resto del backend continúan operando normalmente y las capacidades nativas permanecen deshabilitadas.

## Validaciones cruzadas

- `collector_id` puede coincidir entre ambos perfiles (misma cuenta vendedora).
- `application_id` **debe** ser distinto cuando ambos perfiles están configurados.
- `webhook_secret` **debe** ser distinto y no vacío en ambos perfiles.
- `MERCADO_PAGO_ENVIRONMENT` (`test` / `production`) debe coincidir con `APP_ENV`.
- Todos los secretos usan `SecretStr` (`repr=False`) y `hide_input_in_errors=True` en Pydantic.

## Rotación de credenciales y estrategia de retirada

- **Rotación de Access Token / Webhook Secret** dentro del mismo `(collector_id, application_id, environment)`: el `financial_context` no cambia y los intentos previos siguen siendo recuperables y conciliables.
- **Cambio de `application_id` o `collector_id`:** no es una rotación simple; los intentos previos se bloquean (`409`) y derivan a revisión segura.
- **Retirada futura de variables legacy (`MERCADO_PAGO_*`):** una vez migrado Checkout Pro en Render a `MP_PRO_*` y verificada la operación, las variables históricas podrán retirarse en una versión mayor posterior.
