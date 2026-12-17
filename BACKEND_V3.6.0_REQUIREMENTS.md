# Requisitos del Backend FastAPI V3.6.0 para DulceGestión Mobile V3.2.0 (Propuesta para Codex)

> **Estado:** Propuesta de contrato. Flutter **no** invoca ninguna de estas rutas mientras `AppConfig.supportsNativeCardPayments == false` y el OpenAPI V3.6.0 no esté publicado.

## 1. Capacidades de Pago
- `GET /mobile/payments/capabilities`
  - Respuesta esperada: `{ "native_payments_enabled": bool, "saved_cards_enabled": bool, "checkout_pro_available": bool, "requires_3ds": bool, "supported_brands": ["visa", "mastercard", "amex"] }`.

## 2. Cartera Digital (Clientes y Tarjetas Guardadas de Mercado Pago)
- `GET /mobile/payments/cards`: lista tarjetas guardadas del cliente autenticado (`id`, `brand`, `last_four`, `expiration_month`, `expiration_year`, `cardholder_name`, `is_default`). **Nunca** devolver PAN ni CVV.
- `POST /mobile/payments/cards`: registra una tarjeta usando exclusivamente `card_token` (generado por Core Methods SDK) y `set_as_default: bool`.
- `PATCH /mobile/payments/cards/{card_id}/default`: establece tarjeta predeterminada.
- `DELETE /mobile/payments/cards/{card_id}`: elimina la tarjeta en Mercado Pago y en la base de datos.

## 3. Pagos Nativos con Tarjeta Nueva y Guardada
- `POST /mobile/orders/{order_id}/payments/card` (Header obligatorio: `Idempotency-Key`)
  - Tarjeta nueva: `{ "card_token": "...", "installments": 1, "save_card": bool }`
  - Tarjeta guardada: `{ "card_id": "...", "security_code_token": "...", "installments": 1 }`
  - Configuración obligatoria hacia Mercado Pago México: `three_d_secure_mode: "optional"`, `capture: true`.
  - Respuesta: `{ "pago_id", "estado", "estado_checkout", "estado_pedido", "estado_reserva", "accion", "three_ds_url": string|null }`.

## 4. Continuación 3DS 2.0 y Recuperación de Operaciones Inciertas
- `GET /mobile/orders/{order_id}/payments/{payment_id}`: consulta estado financiero y comercial conciliado sin duplicar cobros.
- `POST /mobile/orders/{order_id}/payments/{payment_id}/3ds-continue`: confirma reanudación tras challenge 3DS 2.0 oficial.
