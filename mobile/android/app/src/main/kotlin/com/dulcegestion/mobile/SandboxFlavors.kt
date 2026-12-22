package com.dulcegestion.mobile

/**
 * Flavors autorizados para captura de tarjeta Checkout API Native y 3DS.
 * Ambos consumen exclusivamente el backend Staging con Mercado Pago Sandbox:
 * "staging" (app QA) y "demo" (app normal de demostración).
 * El flavor "production" queda excluido.
 */
internal val SANDBOX_FLAVORS = setOf("staging", "demo")
