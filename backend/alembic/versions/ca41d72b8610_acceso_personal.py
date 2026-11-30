"""Identidad individual y activación presencial para el personal.

Revision ID: ca41d72b8610
Revises: d209ec761501
"""

from alembic import op

revision = "ca41d72b8610"
down_revision = "d209ec761501"
branch_labels = None
depends_on = None


def upgrade():
    # Un solo corte transaccional: ninguna alta concurrente escapa del backfill.
    op.execute("LOCK TABLE public.roles, public.usuarios, public.empleados IN SHARE ROW EXCLUSIVE MODE")
    op.execute("""
        DO $$ BEGIN
          IF (SELECT count(*) FROM public.roles
              WHERE (id,nombre) IN ((1,'Administrador'),(2,'Empleado'),(3,'Cliente'))) <> 3 THEN
            RAISE EXCEPTION 'El catálogo de roles no coincide con el contrato del backend';
          END IF;
          IF EXISTS (SELECT 1 FROM public.empleados e JOIN public.usuarios u ON u.id=e.usuario_id
                     JOIN public.roles r ON r.id=u.rol_id WHERE r.nombre <> 'Empleado') THEN
            RAISE EXCEPTION 'Revisar empleados con un rol incompatible antes de migrar';
          END IF;
        END $$""")
    op.execute("""
        ALTER TABLE public.usuarios
          ADD COLUMN IF NOT EXISTS username varchar(50),
          ADD COLUMN session_version integer NOT NULL DEFAULT 0,
          ALTER COLUMN password_hash DROP NOT NULL,
          ALTER COLUMN email DROP NOT NULL
    """)
    # Conservar primero los nombres preexistentes. Cuando dos formas distintas
    # convergen al normalizarlas, prevalece la forma canónica y después el menor ID.
    op.execute("ALTER TABLE public.usuarios ALTER COLUMN username DROP NOT NULL")
    op.execute("""
        CREATE TEMP TABLE dg_usernames_anteriores ON COMMIT DROP AS
        SELECT id, normalizado,
               row_number() OVER (
                   PARTITION BY normalizado ORDER BY (username = normalizado) DESC, id
               ) AS prioridad
        FROM (SELECT id, username, lower(btrim(username) COLLATE "C") AS normalizado
              FROM public.usuarios WHERE username IS NOT NULL) candidatos
    """)
    op.execute("CREATE UNIQUE INDEX ON dg_usernames_anteriores(id)")
    op.execute("""
        DO $$ BEGIN
          IF EXISTS (SELECT 1 FROM pg_temp.dg_usernames_anteriores
                     WHERE normalizado !~ '^[a-z0-9._-]{3,50}$') THEN
            RAISE EXCEPTION 'Existen usernames fuera del alfabeto o longitud permitidos';
          END IF;
        END $$""")
    op.execute("""
        UPDATE public.usuarios u SET username=NULL FROM pg_temp.dg_usernames_anteriores a
        WHERE u.id=a.id AND a.prioridad>1
    """)
    op.execute("""
        UPDATE public.usuarios u SET username=a.normalizado FROM pg_temp.dg_usernames_anteriores a
        WHERE u.id=a.id AND a.prioridad=1 AND u.username IS DISTINCT FROM a.normalizado
    """)
    op.execute("CREATE UNIQUE INDEX uq_usuario_username ON public.usuarios(username)")
    op.execute("""
        DO $$
        DECLARE usuario record; base text; candidato text; sufijo integer;
        BEGIN
          FOR usuario IN SELECT u.id, r.nombre, a.normalizado FROM public.usuarios u
                JOIN public.roles r ON r.id=u.rol_id
                LEFT JOIN pg_temp.dg_usernames_anteriores a ON a.id=u.id
                WHERE u.username IS NULL AND (a.id IS NOT NULL OR r.nombre IN ('Administrador','Empleado'))
                ORDER BY (a.id IS NULL), u.id
          LOOP
            base := coalesce(usuario.normalizado,
                    (CASE usuario.nombre WHEN 'Administrador' THEN 'admin-' ELSE 'empleado-' END) || usuario.id);
            candidato := base;
            sufijo := 0;
            WHILE EXISTS (SELECT 1 FROM public.usuarios WHERE username=candidato) LOOP
              sufijo := sufijo+1;
              candidato := left(base,49-length(sufijo::text)) || '-' || sufijo;
            END LOOP;
            UPDATE public.usuarios SET username=candidato WHERE id=usuario.id;
          END LOOP;
        END $$""")
    # Reemplazar los dos triggers identificados; conservar los demás triggers y RLS.
    op.execute("DROP TRIGGER dg_proteger_usuario ON public.usuarios")
    op.execute("DROP TRIGGER dg_proteger_empleado ON public.empleados")
    op.execute("""
        UPDATE public.usuarios u SET activo=false
        FROM public.roles r
        WHERE u.activo AND u.rol_id=r.id AND r.nombre='Empleado'
          AND NOT EXISTS (
            SELECT 1 FROM public.empleados e
            LEFT JOIN gestion_interna.expediente x ON x.empleado_id=e.id
            WHERE e.usuario_id=u.id AND e.activo AND (x.estado IS NULL OR x.estado='APROBADO'))
    """)
    op.execute("""
        UPDATE public.usuarios u SET activo=false, password_hash=NULL
        WHERE u.password_hash='!pendiente' AND EXISTS
          (SELECT 1 FROM public.roles r WHERE r.id=u.rol_id AND r.nombre IN ('Administrador','Empleado'))
    """)
    op.execute("""
        UPDATE public.empleados e SET activo=false FROM public.usuarios u
        WHERE e.usuario_id=u.id AND e.activo AND NOT u.activo
    """)
    op.execute("""
        UPDATE gestion_interna.expediente
        SET token_hash=NULL, codigo_hash=NULL, vence=NULL, codigo_vence=NULL, siguiente_codigo=NULL
        WHERE token_hash IS NOT NULL OR codigo_hash IS NOT NULL OR vence IS NOT NULL
              OR codigo_vence IS NOT NULL OR siguiente_codigo IS NOT NULL
    """)
    op.execute("""
        UPDATE gestion_interna.correo SET estado='CANCELADO',contenido=NULL
        WHERE estado IN ('LISTO','REVISAR','CONCILIAR')
    """)
    op.execute("""
        UPDATE gestion_interna.lote SET estado='CANCELADO' WHERE estado IN ('PREVIO','CONFIRMADO')
    """)
    op.execute("""
        ALTER TABLE public.usuarios
          ADD CONSTRAINT ck_usuario_username CHECK (username COLLATE "C" ~ '^[a-z0-9._-]{3,50}$'),
          ADD CONSTRAINT ck_usuario_identificador CHECK (username IS NOT NULL OR email IS NOT NULL),
          ADD CONSTRAINT ck_usuario_email_no_vacio CHECK (email IS NULL OR length(btrim(email))>0),
          ADD CONSTRAINT ck_usuario_activo_hash CHECK (NOT activo OR password_hash IS NOT NULL),
          ADD CONSTRAINT ck_usuario_session_version CHECK (session_version >= 0)
    """)
    op.execute("""
        CREATE TABLE gestion_interna.credencial_acceso (
          usuario_id bigint PRIMARY KEY REFERENCES public.usuarios(id),
          proposito text NOT NULL CHECK (proposito IN ('activacion','restablecimiento')),
          codigo_hash text NOT NULL, creado timestamptz NOT NULL DEFAULT now(),
          vence timestamptz NOT NULL, intentos integer NOT NULL DEFAULT 0 CHECK (intentos>=0),
          usado timestamptz
        )
    """)
    op.execute("""
        CREATE TABLE gestion_interna.auditoria_acceso (
          id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
          actor_id bigint REFERENCES public.usuarios(id),
          usuario_id bigint NOT NULL REFERENCES public.usuarios(id),
          accion text NOT NULL, fecha timestamptz NOT NULL DEFAULT now()
        )
    """)
    op.execute("""
        CREATE INDEX ix_auditoria_acceso_usuario_fecha ON gestion_interna.auditoria_acceso(usuario_id, fecha DESC)
    """)
    op.execute("""
        CREATE OR REPLACE FUNCTION gestion_interna.validar_usuario() RETURNS trigger
        LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $$
        DECLARE rol text;
        BEGIN
          SELECT nombre INTO STRICT rol FROM public.roles WHERE id=NEW.rol_id;
          IF (rol IN ('Administrador','Empleado') AND NEW.username IS NULL)
             OR (rol='Cliente' AND NEW.email IS NULL) THEN
            RAISE EXCEPTION 'Falta el identificador requerido para el rol' USING ERRCODE='23514';
          END IF;
          IF TG_OP='UPDATE' AND NEW.rol_id IS DISTINCT FROM OLD.rol_id
             AND rol <> 'Empleado' AND EXISTS (SELECT 1 FROM public.empleados WHERE usuario_id=OLD.id) THEN
            RAISE EXCEPTION 'El empleado requiere su rol operativo' USING ERRCODE='23514';
          END IF;
          RETURN NEW;
        END $$""")
    op.execute("""
        CREATE TRIGGER dg_proteger_usuario BEFORE INSERT OR UPDATE OF rol_id,username,email
        ON public.usuarios FOR EACH ROW EXECUTE FUNCTION gestion_interna.validar_usuario()
    """)
    op.execute("""
        CREATE OR REPLACE FUNCTION gestion_interna.validar_empleado() RETURNS trigger
        LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $$
        BEGIN
          IF TG_OP='UPDATE' AND (NEW.usuario_id <> OLD.usuario_id OR NEW.numero_empleado <> OLD.numero_empleado) THEN
            RAISE EXCEPTION 'El usuario y número del empleado son permanentes' USING ERRCODE='23514';
          END IF;
          IF NOT EXISTS (SELECT 1 FROM public.usuarios u JOIN public.roles r ON r.id=u.rol_id
                         WHERE u.id=NEW.usuario_id AND r.nombre='Empleado' FOR SHARE OF u) THEN
            RAISE EXCEPTION 'El usuario requiere rol de empleado' USING ERRCODE='23514';
          END IF;
          RETURN NEW;
        END $$""")
    op.execute("""
        CREATE TRIGGER dg_proteger_empleado BEFORE INSERT OR UPDATE OF usuario_id,numero_empleado
        ON public.empleados FOR EACH ROW EXECUTE FUNCTION gestion_interna.validar_empleado()
    """)
    _protect_last_administrator()
    _restrict_data_api()


def _protect_last_administrator():
    op.execute("""
        CREATE TABLE gestion_interna.control_administradores (
          id integer PRIMARY KEY CHECK(id=1),
          cantidad bigint NOT NULL CHECK(cantidad>=0)
        )
    """)
    op.execute("""
        INSERT INTO gestion_interna.control_administradores
        SELECT 1, count(*) FROM public.usuarios WHERE rol_id=1 AND activo
    """)
    # Las escrituras en la misma fila serializan las bajas concurrentes incluso
    # bajo REPEATABLE READ (el perdedor recibe un error de serialización).
    op.execute("""
        CREATE FUNCTION gestion_interna.contar_administradores() RETURNS trigger
        LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
        DECLARE anterior boolean := false; nuevo boolean := false;
        BEGIN
          IF TG_OP<>'INSERT' THEN anterior := OLD.rol_id=1 AND OLD.activo; END IF;
          IF TG_OP<>'DELETE' THEN nuevo := NEW.rol_id=1 AND NEW.activo; END IF;
          IF nuevo AND NOT anterior THEN
            UPDATE gestion_interna.control_administradores SET cantidad=cantidad+1 WHERE id=1;
          ELSIF anterior AND NOT nuevo THEN
            UPDATE gestion_interna.control_administradores SET cantidad=cantidad-1 WHERE id=1 AND cantidad>1;
            IF NOT FOUND THEN
              RAISE EXCEPTION 'Se requiere al menos un administrador activo' USING ERRCODE='23514';
            END IF;
          END IF;
          RETURN NULL;
        END $$""")
    op.execute("REVOKE ALL ON FUNCTION gestion_interna.contar_administradores() FROM PUBLIC")
    op.execute("""
        CREATE TRIGGER dg_contar_administradores AFTER INSERT OR DELETE OR UPDATE OF activo,rol_id
        ON public.usuarios FOR EACH ROW EXECUTE FUNCTION gestion_interna.contar_administradores()
    """)
    op.execute("""
        CREATE FUNCTION gestion_interna.conservar_rol_administrativo() RETURNS trigger
        LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $$
        BEGIN
          IF OLD.id=1 AND (TG_OP='DELETE' OR NEW.id<>1 OR NEW.nombre<>'Administrador' OR NOT NEW.activo) THEN
            RAISE EXCEPTION 'El rol administrativo debe mantenerse habilitado' USING ERRCODE='23514';
          END IF;
          IF TG_OP='DELETE' THEN RETURN OLD; END IF;
          RETURN NEW;
        END $$""")
    op.execute("""
        CREATE TRIGGER dg_proteger_rol_admin BEFORE DELETE OR UPDATE OF id,nombre,activo ON public.roles
        FOR EACH ROW EXECUTE FUNCTION gestion_interna.conservar_rol_administrativo()
    """)


def _restrict_data_api():
    # RLS filtra filas, pero no oculta las columnas de una fila visible.
    # Revocar igualmente grants por columna ya existentes en las tablas afectadas.
    op.execute("""
        DO $$
        DECLARE destinatario text; rol text; columnas text; tabla regclass;
        BEGIN
          FOR destinatario IN SELECT 'PUBLIC' UNION ALL
            SELECT rolname FROM pg_roles WHERE rolname IN ('anon','authenticated')
          LOOP
            rol := CASE WHEN destinatario='PUBLIC' THEN 'PUBLIC' ELSE quote_ident(destinatario) END;
            EXECUTE 'REVOKE ALL ON public.usuarios FROM '||rol;
            FOREACH tabla IN ARRAY ARRAY['public.usuarios'::regclass,'public.empleados'::regclass,
                                         'public.roles'::regclass,'public.sucursales'::regclass] LOOP
              SELECT string_agg(quote_ident(attname), ',') INTO columnas FROM pg_attribute
              WHERE attrelid=tabla AND attnum>0 AND NOT attisdropped;
              IF tabla='public.usuarios'::regclass THEN
                EXECUTE format('REVOKE ALL (%s) ON %s FROM %s', columnas, tabla, rol);
              ELSE
                -- Las asignaciones y estados pasan por la API con auditoría y RBAC.
                EXECUTE format('REVOKE INSERT,UPDATE,DELETE,TRUNCATE,TRIGGER,REFERENCES ON %s FROM %s', tabla, rol);
                EXECUTE format('REVOKE INSERT (%s),UPDATE (%s),REFERENCES (%s) ON %s FROM %s',
                               columnas,columnas,columnas,tabla,rol);
              END IF;
            END LOOP;
            EXECUTE 'REVOKE ALL ON SCHEMA gestion_interna FROM '||rol;
            EXECUTE 'REVOKE ALL ON ALL TABLES IN SCHEMA gestion_interna FROM '||rol;
            EXECUTE 'REVOKE ALL ON ALL SEQUENCES IN SCHEMA gestion_interna FROM '||rol;
          END LOOP;
          IF EXISTS (SELECT 1 FROM pg_roles r WHERE r.rolname IN ('anon','authenticated') AND
               (has_any_column_privilege(r.oid,'public.usuarios','SELECT,INSERT,UPDATE,REFERENCES')
                OR has_table_privilege(r.oid,'public.usuarios','DELETE,TRUNCATE,TRIGGER')
                OR EXISTS (SELECT 1 FROM unnest(ARRAY['public.empleados'::regclass,'public.roles'::regclass,
                              'public.sucursales'::regclass]) AS secured(relid)
                          WHERE has_any_column_privilege(r.oid,secured.relid,'INSERT,UPDATE,REFERENCES')
                             OR has_table_privilege(r.oid,secured.relid,'DELETE,TRUNCATE,TRIGGER'))
                OR has_schema_privilege(r.oid,'gestion_interna','USAGE'))) THEN
            RAISE EXCEPTION 'Persisten privilegios heredados de la Data API: revisar grants y membresías';
          END IF;
        END $$""")


def downgrade():
    raise RuntimeError(
        "Las cuentas sin correo y las activaciones nuevas son incompatibles con la versión anterior. "
        "Requiere conciliación y restauración supervisada del respaldo verificado."
    )
