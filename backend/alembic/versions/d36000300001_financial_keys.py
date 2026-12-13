"""Decisiones duraderas por clave financiera nativa."""
from alembic import op

revision = "d36000300001"
down_revision = "d36000200001"
branch_labels = depends_on = None


def upgrade():
    op.execute("""CREATE TABLE gestion_interna.claves_mp (
        clave varchar(100) PRIMARY KEY,
        usuario_id bigint NOT NULL REFERENCES public.usuarios(id),
        pedido_id bigint REFERENCES public.pedidos(id),
        contexto varchar(64) NOT NULL CHECK (length(contexto)=64),
        cerrada boolean NOT NULL,
        huella varchar(64) UNIQUE,
        creada timestamptz NOT NULL DEFAULT now(),
        CHECK (NOT cerrada OR huella IS NULL))""")
    op.execute("ALTER TABLE gestion_interna.claves_mp ENABLE ROW LEVEL SECURITY")
    op.execute("REVOKE ALL ON gestion_interna.claves_mp FROM PUBLIC")
    op.execute("""DO $$ DECLARE r text; BEGIN
        FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
            IF EXISTS(SELECT FROM pg_roles WHERE rolname=r) THEN
                EXECUTE format('REVOKE ALL ON gestion_interna.claves_mp FROM %I', r);
            END IF;
        END LOOP;
    END $$""")


def downgrade():
    op.execute("LOCK TABLE gestion_interna.claves_mp IN ACCESS EXCLUSIVE MODE")
    op.execute("""DO $$ BEGIN IF EXISTS (SELECT FROM gestion_interna.claves_mp)
        THEN RAISE EXCEPTION 'Conservar las decisiones financieras'; END IF; END $$""")
    op.execute("DROP TABLE gestion_interna.claves_mp")
