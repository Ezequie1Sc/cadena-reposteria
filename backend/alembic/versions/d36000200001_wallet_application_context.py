"""Registra la procedencia de aplicación nativa en carteras de Mercado Pago."""
from alembic import op

revision = "d36000200001"
down_revision = "d36000100001"
branch_labels = depends_on = None


def upgrade():
    op.execute("""ALTER TABLE gestion_interna.carteras_mp
        ADD COLUMN aplicacion bigint CHECK (aplicacion IS NULL OR aplicacion > 0)""")


def downgrade():
    op.execute("LOCK TABLE gestion_interna.carteras_mp IN ACCESS EXCLUSIVE MODE")
    op.execute("""DO $$ BEGIN
        IF EXISTS (SELECT 1 FROM gestion_interna.carteras_mp WHERE aplicacion IS NOT NULL) THEN
            RAISE EXCEPTION 'Conservar la procedencia de aplicación de las carteras registradas';
        END IF;
    END $$""")
    op.execute("ALTER TABLE gestion_interna.carteras_mp DROP COLUMN aplicacion")
