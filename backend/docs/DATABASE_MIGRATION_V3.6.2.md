# Migración de Base de Datos — DulceGestión Backend V3.6.2

## Identificación
- **Revisión:** `d36000200001` (`alembic/versions/d36000200001_wallet_application_context.py`)
- **Revisión anterior:** `d36000100001`
- **Naturaleza:** Aditiva, no destructiva, sin backfill automático.

## Cambio de esquema
```sql
ALTER TABLE gestion_interna.carteras_mp
    ADD COLUMN aplicacion bigint CHECK (aplicacion IS NULL OR aplicacion > 0);
```

## Garantías preservadas
- Conserva todos los registros históricos (`aplicacion = NULL` sin invención de datos).
- Conserva `UNIQUE (ambiente, comercio, cliente_id)`, `UNIQUE (ambiente, comercio, cliente_externo)`, RLS y `REVOKE ALL` de `PUBLIC`, `anon` y `authenticated`.
- Las carteras nuevas persisten `aplicacion = profile.application_id` antes de invocar `POST /v1/customers`.
- Cualquier operación sobre una cartera con `aplicacion IS NULL` o `aplicacion != profile.application_id` se bloquea con `HTTP 409` sin realizar llamadas externas.

## Estrategia de downgrade y rollback
- `downgrade()` adquiere `LOCK TABLE gestion_interna.carteras_mp IN ACCESS EXCLUSIVE MODE` y **aborta** con excepción si existe al menos una fila con `aplicacion IS NOT NULL`, evitando destruir silenciosamente información de procedencia financiera.
- Si se requiere rollback de código tras registrar carteras nuevas con `aplicacion IS NOT NULL`, conservar la columna en PostgreSQL y suspender creación (`MERCADO_PAGO_SAVED_CARDS_ENABLED=false`).
- **No ejecutada en Supabase ni producción.** Validada únicamente sobre PostgreSQL 18.6 aislado (`upgrade d36000100001 -> upgrade d36000200001 -> downgrade d36000100001 -> upgrade head`).
