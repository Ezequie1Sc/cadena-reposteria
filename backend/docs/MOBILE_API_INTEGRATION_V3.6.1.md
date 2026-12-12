# Contrato móvil V3.6.1

Flutter V3.2.1 puede seguir consultando capacidades y las rutas publicadas de pago y cartera. Para V3.2.2 agregue los dos GET documentados en el handoff. Ambos utilizan Authorization Bearer e Idempotency-Key, sin cuerpo. Las respuestas financieras deben tratarse como privadas en cachés, trazas y analítica.

401 requiere restablecer sesión, 403 indica acceso denegado y 422 indica cabecera o solicitud inválida. Respete Retry-After en 429. Ante 503 o timeout, preserve el UUID y el pedido. Recupere la misma operación tras restaurar la conexión.
