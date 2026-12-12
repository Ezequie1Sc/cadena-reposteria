# Configuración de Render — DulceGestión Backend V3.6.2

> **Importante:** No modificar Render de producción ni conectar credenciales de prueba a la base productiva. Los valores mostrados son estrictamente ficticios.

## Tabla de variables (Staging / Homologación vs Producción)

| Variable | Perfil | Obligatoria | Staging / Homologación (ficticio) | Producción (ficticio) | Uso |
|---|---|---|---|---|---|
| `APP_ENV` | Compartida | Sí | `staging` | `production` | Entorno |
| `MERCADO_PAGO_ENVIRONMENT` | Compartida | Sí | `test` | `production` | Coherencia de ambiente |
| `MERCADO_PAGO_HOMOLOGACION` | Compartida | No | `true` | `false` | Solo homologación aislada |
| `MERCADO_PAGO_ENABLED` | Pro | No | `true` / `false` | `true` | Creación Checkout Pro |
| `MERCADO_PAGO_NATIVE_PAYMENTS_ENABLED` | Native | No | `true` | `false` (hasta homologación) | Creación Checkout API |
| `MERCADO_PAGO_SAVED_CARDS_ENABLED` | Native | No | `true` | `false` (hasta homologación) | Cartera digital |
| `MERCADO_PAGO_NATIVE_QA_RESTRICTED` | QA | No | `true` | `false` | Modo QA restringido |
| `MERCADO_PAGO_NATIVE_QA_ALLOWLIST` | QA | No | `[101, 102]` | `[]` | IDs autenticados permitidos |
| `MP_PRO_ACCESS_TOKEN` | Pro | Sí (o legacy) | `TEST-pro-token-ficticio` | `APP_USR-pro-token-ficticio` | Creación, consulta, conciliación Pro |
| `MP_PRO_PUBLIC_KEY` | Pro | No | *(opcional)* | *(opcional)* | Opcional en Pro |
| `MP_PRO_APPLICATION_ID` | Pro | Sí (o legacy) | `8043810759076007` | `8043810759076007` | Identidad aplicación Pro |
| `MP_PRO_COLLECTOR_ID` | Pro | Sí (o legacy) | `123456789` | `123456789` | Cuenta vendedora |
| `MP_PRO_WEBHOOK_SECRET` | Pro | Sí (o legacy) | `whsec_pro_ficticio` | `whsec_pro_prod_ficticio` | HMAC `/webhooks/mercado-pago` |
| `MP_NATIVE_ACCESS_TOKEN` | Native | Sí (para Native) | `TEST-native-token-ficticio` | `APP_USR-native-token-ficticio` | Creación, consulta, cartera, conciliación |
| `MP_NATIVE_PUBLIC_KEY` | Native | Sí (para Native) | `TEST-native-pk-ficticio` | `APP_USR-native-pk-ficticio` | Entregada a Flutter en `/capacidades` |
| `MP_NATIVE_APPLICATION_ID` | Native | Sí (para Native) | `9000000000000002` | `9000000000000002` | Identidad aplicación Native (≠ Pro) |
| `MP_NATIVE_COLLECTOR_ID` | Native | Sí (para Native) | `123456789` | `123456789` | Cuenta vendedora (puede coincidir con Pro) |
| `MP_NATIVE_WEBHOOK_SECRET` | Native | Sí (para Native) | `whsec_native_ficticio` | `whsec_native_prod_ficticio` | HMAC `/webhooks/mercado-pago/checkout-api` (≠ Pro) |
| `MERCADO_PAGO_NOTIFICATION_URL` | Pro | Sí si Pro activo | `https://staging.example/webhooks/mercado-pago` | `https://cadena-reposteria.onrender.com/webhooks/mercado-pago` | URL HTTPS Pro |
| `MERCADO_PAGO_SUCCESS_URL` | Pro | Sí si Pro activo | `https://app.example/ok` | `https://app.example/ok` | Retorno Pro |
| `MERCADO_PAGO_FAILURE_URL` | Pro | Sí si Pro activo | `https://app.example/fail` | `https://app.example/fail` | Retorno Pro |
| `MERCADO_PAGO_PENDING_URL` | Pro | Sí si Pro activo | `https://app.example/pending` | `https://app.example/pending` | Retorno Pro |

## Variables obsoletas (compatibilidad temporal únicamente para Checkout Pro)
`MERCADO_PAGO_ACCESS_TOKEN`, `MERCADO_PAGO_APPLICATION_ID`, `MERCADO_PAGO_COLLECTOR_ID`, `MERCADO_PAGO_WEBHOOK_SECRET`, `MERCADO_PAGO_PUBLIC_KEY`, `MERCADO_PAGO_NATIVE_WEBHOOK_SECRET`.
