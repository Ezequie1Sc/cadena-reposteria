# Alcance de Customers y Cards — V3.6.2

## Esquema y aislamiento
- Se conserva `gestion_interna.carteras_mp(ambiente, comercio, cliente_id)` y se agrega trazabilidad de procedencia `aplicacion bigint CHECK (aplicacion IS NULL OR aplicacion > 0)` mediante la migración aditiva `d36000200001` (con RLS y `REVOKE ALL FROM PUBLIC/anon/authenticated`).
- Cualquier operación sobre una cartera con `aplicacion IS NULL` o `aplicacion != profile.application_id` se bloquea con `HTTP 409` sin realizar llamadas externas.
- Todas las operaciones de cartera (`/movil/cartera/tarjetas*` y uso de `tarjeta_id` en pagos nativos) utilizan **exclusivamente** el perfil `CHECKOUT_API` (`MP_NATIVE_*`).
- Checkout Pro nunca accede a `carteras_mp`, `tarjetas_mp` ni `altas_tarjeta_mp`.
- Cada lectura/alta/eliminación valida propiedad del usuario (`own_customer`), `collector_id` (`user_id == profile.collector_id`), y `live_mode == (profile.environment == "production")`.

## Limitación y reemplazo de aplicación nativa
- La interoperabilidad de `customer_id`/`card_id` entre distintas aplicaciones de una misma cuenta vendedora **no está garantizada por documentación oficial** y permanece **pendiente de homologación externa**.
- En caso de reemplazar `DulceGestion-Native` por otra aplicación del mismo comercio, no deben asumirse tarjetas históricas como interoperables sin verificación/homologación previa; el backend no elimina ni duplica tarjetas automáticamente.
- No se almacenan PAN, CVV ni tokens temporales. El registro de tarjeta permanece como operación independiente con consentimiento explícito.
