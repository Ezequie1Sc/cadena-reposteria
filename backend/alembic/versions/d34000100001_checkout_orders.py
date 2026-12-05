"""Identidad y solicitud recuperable de Checkout Pro Orders."""
from alembic import op

revision = "d34000100001"
down_revision = "d33000100001"
branch_labels = depends_on = None


def upgrade():
    op.execute("""ALTER TABLE gestion_interna.intentos_mp
        ADD COLUMN orden_externa varchar(64) UNIQUE,
        ADD COLUMN clave_orden varchar(36) UNIQUE,
        ADD COLUMN solicitud_orden json,
        ADD CONSTRAINT ck_mp_solicitud_orden CHECK (
            (clave_orden IS NULL) = (solicitud_orden IS NULL)
            AND (orden_externa IS NULL OR clave_orden IS NOT NULL))""")
    op.execute("ALTER TABLE gestion_interna.eventos_mp ALTER COLUMN pago_externo TYPE varchar(64)")


def downgrade():
    op.execute("LOCK TABLE gestion_interna.intentos_mp, gestion_interna.eventos_mp IN ACCESS EXCLUSIVE MODE")
    op.execute("""DO $$ BEGIN IF EXISTS (SELECT FROM gestion_interna.intentos_mp WHERE clave_orden IS NOT NULL)
        OR EXISTS (SELECT FROM gestion_interna.eventos_mp WHERE pago_externo !~ '^[0-9]{1,32}$') THEN
        RAISE EXCEPTION 'Conservar el historial de Orders'; END IF; END $$""")
    op.execute("ALTER TABLE gestion_interna.eventos_mp ALTER COLUMN pago_externo TYPE varchar(32)")
    op.execute("""ALTER TABLE gestion_interna.intentos_mp DROP CONSTRAINT ck_mp_solicitud_orden,
        DROP COLUMN solicitud_orden, DROP COLUMN clave_orden, DROP COLUMN orden_externa""")
