"""Códigos efímeros de autoservicio en el esquema privado."""
from alembic import op

revision = "d38000100001"
down_revision = "d36000300001"
branch_labels = depends_on = None


def upgrade():
    op.execute("""CREATE TABLE gestion_interna.codigo_cliente (
        clave varchar(64) PRIMARY KEY, digest varchar(64) NOT NULL,
        vence timestamptz NOT NULL, intentos integer NOT NULL CHECK (intentos >= 0),
        verificado boolean NOT NULL)""")
    op.execute("CREATE INDEX ix_codigo_cliente_vence ON gestion_interna.codigo_cliente (vence)")
    op.execute("ALTER TABLE gestion_interna.codigo_cliente ENABLE ROW LEVEL SECURITY")
    op.execute("REVOKE ALL ON gestion_interna.codigo_cliente FROM PUBLIC")
    op.execute("""DO $$ DECLARE r text; BEGIN
        FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
            IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname=r) THEN
                EXECUTE format('REVOKE ALL ON gestion_interna.codigo_cliente FROM %I', r);
            END IF;
        END LOOP;
    END $$""")


def downgrade():
    op.execute("DROP TABLE gestion_interna.codigo_cliente")
