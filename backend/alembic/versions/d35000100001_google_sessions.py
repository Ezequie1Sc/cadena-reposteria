"""Identidad y sesiones de cliente en el esquema privado."""
from alembic import op

revision = "d35000100001"
down_revision = "d34000100001"
branch_labels = depends_on = None


def upgrade():
    op.execute("""CREATE TABLE gestion_interna.desafios_google (
        digest varchar(64) PRIMARY KEY, vence timestamptz NOT NULL)""")
    op.execute("CREATE INDEX ix_desafios_google_vence ON gestion_interna.desafios_google(vence)")
    op.execute("""CREATE TABLE gestion_interna.identidades_google (
        sub varchar(255) PRIMARY KEY, usuario_id bigint NOT NULL UNIQUE
        REFERENCES public.usuarios(id) ON DELETE CASCADE)""")
    op.execute("""CREATE TABLE gestion_interna.sesiones_usuario (
        id varchar(36) PRIMARY KEY, usuario_id bigint NOT NULL REFERENCES public.usuarios(id) ON DELETE CASCADE,
        version integer NOT NULL, creada timestamptz NOT NULL DEFAULT now(),
        ultima_actividad timestamptz NOT NULL DEFAULT now(), vence timestamptz NOT NULL,
        revocada boolean NOT NULL DEFAULT false)""")
    op.execute("CREATE INDEX ix_sesiones_usuario_usuario_id ON gestion_interna.sesiones_usuario(usuario_id)")
    op.execute("""CREATE TABLE gestion_interna.tokens_renovacion (
        digest varchar(64) PRIMARY KEY, sesion_id varchar(36) NOT NULL
        REFERENCES gestion_interna.sesiones_usuario(id) ON DELETE CASCADE, usado boolean NOT NULL DEFAULT false)""")
    op.execute("CREATE INDEX ix_tokens_renovacion_sesion_id ON gestion_interna.tokens_renovacion(sesion_id)")
    op.execute("""REVOKE ALL ON gestion_interna.identidades_google, gestion_interna.sesiones_usuario,
        gestion_interna.tokens_renovacion, gestion_interna.desafios_google FROM PUBLIC""")
    op.execute("""DO $$ DECLARE r text; BEGIN FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
        IF EXISTS(SELECT FROM pg_roles WHERE rolname=r) THEN
        EXECUTE format('REVOKE ALL ON gestion_interna.identidades_google, gestion_interna.sesiones_usuario,
            gestion_interna.tokens_renovacion, gestion_interna.desafios_google FROM %I',r); END IF; END LOOP; END $$""")


def downgrade():
    op.execute("""LOCK TABLE gestion_interna.identidades_google, gestion_interna.sesiones_usuario,
        gestion_interna.tokens_renovacion IN ACCESS EXCLUSIVE MODE""")
    op.execute("""DO $$ BEGIN IF EXISTS (SELECT FROM gestion_interna.identidades_google)
        OR EXISTS (SELECT FROM gestion_interna.sesiones_usuario) THEN
        RAISE EXCEPTION 'Conservar cuentas federadas y sesiones'; END IF; END $$""")
    op.execute("DROP TABLE gestion_interna.tokens_renovacion")
    op.execute("DROP TABLE gestion_interna.sesiones_usuario")
    op.execute("DROP TABLE gestion_interna.identidades_google")
    op.execute("DROP TABLE gestion_interna.desafios_google")
