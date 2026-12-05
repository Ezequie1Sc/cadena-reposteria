"""Persistencia privada de intentos y conciliación de Checkout Pro."""
from alembic import op

revision = "d33000100001"
down_revision = "d32000100001"
branch_labels = depends_on = None


def provider_constraint(values):
    op.execute("ALTER TABLE public.pagos DROP CONSTRAINT pagos_proveedor_check")
    op.execute(f"ALTER TABLE public.pagos ADD CONSTRAINT pagos_proveedor_check CHECK (proveedor IN ({values}))")


def upgrade():
    provider_constraint("'INTERNO','STRIPE','OTRO','MERCADO_PAGO'")
    op.execute("""INSERT INTO public.metodos_pago(codigo,nombre,activo)
        VALUES ('MERCADO_PAGO','Mercado Pago',true) ON CONFLICT(codigo) DO NOTHING""")
    op.execute("""CREATE TABLE gestion_interna.intentos_mp (
        pago_id bigint PRIMARY KEY REFERENCES public.pagos(id), referencia varchar(64) NOT NULL UNIQUE,
        preferencia varchar(160) UNIQUE, checkout_url varchar(2048), estado varchar(32) NOT NULL,
        actualizado timestamptz)""")
    op.execute("""CREATE TABLE gestion_interna.eventos_mp (
        pago_externo varchar(32) NOT NULL, version timestamptz NOT NULL, estado varchar(32) NOT NULL,
        resultado varchar(40) NOT NULL, pago_id bigint REFERENCES public.pagos(id),
        moneda varchar(3) NOT NULL, monto numeric(12,2) NOT NULL, reembolsado numeric(12,2) NOT NULL,
        resuelto_por bigint REFERENCES public.usuarios(id), resolucion varchar(200), resuelto_at timestamptz,
        PRIMARY KEY(pago_externo,version))""")
    op.execute("CREATE INDEX ix_eventos_mp_pago_id ON gestion_interna.eventos_mp(pago_id)")
    op.execute("""REVOKE ALL ON gestion_interna.intentos_mp, gestion_interna.eventos_mp FROM PUBLIC""")
    op.execute("""DO $$ DECLARE r text; BEGIN FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
        IF EXISTS(SELECT FROM pg_roles WHERE rolname=r) THEN EXECUTE format(
        'REVOKE ALL ON gestion_interna.intentos_mp, gestion_interna.eventos_mp FROM %I',r);
        END IF; END LOOP; END $$""")


def downgrade():
    op.execute("LOCK TABLE gestion_interna.intentos_mp, gestion_interna.eventos_mp IN ACCESS EXCLUSIVE MODE")
    op.execute("""DO $$ BEGIN IF EXISTS(SELECT FROM gestion_interna.intentos_mp)
        OR EXISTS(SELECT FROM gestion_interna.eventos_mp) THEN
        RAISE EXCEPTION 'La reversión requiere preservar el historial financiero';
        END IF; END $$""")
    provider_constraint("'INTERNO','STRIPE','OTRO'")
    op.execute("DROP TABLE gestion_interna.eventos_mp, gestion_interna.intentos_mp")
