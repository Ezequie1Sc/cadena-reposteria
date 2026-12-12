# Arquitectura Financiera Multiaplicación — DulceGestión Backend V3.6.2

## Principios arquitectónicos

- Un único backend FastAPI, un único repositorio, una única base PostgreSQL (Supabase) y un único servicio Render de producción.
- Una única cuenta vendedora de Mercado Pago (`collector_id`) con dos aplicaciones independientes:
  - **Checkout Pro:** `DulceGestion-Dev` (`Application ID: 8043810759076007`).
  - **Checkout API Orders:** `DulceGestion-Native` (`Application ID` pendiente de confirmar en portal).
- Cero estado global mutable para el perfil activo: cada operación resuelve un `PaymentProfile` inmutable (`frozen=True`).

## Diagrama de flujo

```mermaid
flowchart LR
    Client["Flutter / Angular"] --> API["FastAPI Backend V3.6.2"]
    API --> Reg["PaymentProfileRegistry"]
    Reg -->|"CHECKOUT_PRO"| Pro["PaymentProfile(MP_PRO_* / Legacy)"]
    Reg -->|"CHECKOUT_API"| Nat["PaymentProfile(MP_NATIVE_*)"]
    Pro --> HTTP["mercado_pago.request(profile=...)"]
    Nat --> HTTP
    HTTP -->|"Bearer MP_PRO_ACCESS_TOKEN"| MPPro["Mercado Pago Orders / Preferences"]
    HTTP -->|"Bearer MP_NATIVE_ACCESS_TOKEN"| MPNat["Mercado Pago Orders / Customers & Cards"]
    MPPro -->|"Webhook + MP_PRO_WEBHOOK_SECRET"| WHPro["POST /webhooks/mercado-pago"]
    MPNat -->|"Webhook + MP_NATIVE_WEBHOOK_SECRET"| WHNat["POST /webhooks/mercado-pago/checkout-api"]
```

## Aislamiento de perfiles

- **Creación vs Conciliación:** `PaymentProfileRegistry.resolve(settings, product, for_creation=True|False)` desacopla la disponibilidad de conciliación del flag de creación.
- **Persistencia de contexto:** `gestion_interna.intentos_mp.solicitud_orden["contexto"]` guarda `{"comercio", "aplicacion", "ambiente"}` antes de invocar al proveedor, sin secretos.
- **Esquema PostgreSQL:** Migración aditiva no destructiva `d36000200001` (`carteras_mp.aplicacion bigint CHECK (aplicacion IS NULL OR aplicacion > 0)`), conservando RLS, restricciones e integridad histórica.
