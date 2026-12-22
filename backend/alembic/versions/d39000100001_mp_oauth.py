"""Una vinculación OAuth de pruebas para toda la cadena."""
from alembic import op

revision = "d39000100001"
down_revision = "d38000100001"
branch_labels = depends_on = None


def upgrade():
    op.execute("""CREATE TABLE gestion_interna.mp_oauth (
        id smallint PRIMARY KEY CHECK (id = 1),
        version bigint NOT NULL DEFAULT 0,
        propietario bigint REFERENCES public.usuarios(id),
        aplicacion bigint,
        vendedor bigint,
        vence timestamptz,
        secreto bytea,
        estado_hash varchar(64),
        sesion_hash varchar(64),
        verificador bytea,
        limite timestamptz,
        renovando boolean NOT NULL DEFAULT false,
        CHECK ((vendedor IS NULL) = (secreto IS NULL)),
        CHECK ((vendedor IS NULL) = (vence IS NULL)),
        CHECK (vendedor IS NULL OR estado_hash IS NULL),
        CHECK (NOT renovando OR vendedor IS NOT NULL)
    )""")
    op.execute("INSERT INTO gestion_interna.mp_oauth(id) VALUES (1)")
    op.execute("ALTER TABLE gestion_interna.mp_oauth ENABLE ROW LEVEL SECURITY")
    op.execute("REVOKE ALL ON gestion_interna.mp_oauth FROM PUBLIC")
    op.execute("""DO $$ DECLARE r text; BEGIN
        FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
            IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname=r) THEN
                EXECUTE format('REVOKE ALL ON gestion_interna.mp_oauth FROM %I', r);
            END IF;
        END LOOP;
    END $$""")


def downgrade():
    op.execute("DROP TABLE gestion_interna.mp_oauth")
