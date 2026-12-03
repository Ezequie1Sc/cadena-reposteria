"""Contratos V2, permisos y cumplimiento móvil."""

from alembic import op

revision = "d31000100001"
down_revision = "f321b0042201"
branch_labels = depends_on = None


def upgrade():
    op.execute(
        "ALTER TABLE gestion_interna.acceso_empleado_pos ADD COLUMN gestionar_pedidos boolean NOT NULL DEFAULT true, ADD COLUMN repartir boolean NOT NULL DEFAULT false"
    )
    op.execute(
        "UPDATE public.usuarios u SET session_version=session_version+1 FROM gestion_interna.acceso_empleado_pos a WHERE u.id=a.usuario_id AND a.temporal_hash IS NOT NULL"
    )
    op.execute(
        "ALTER TABLE gestion_interna.acceso_empleado_pos DROP COLUMN temporal_hash,DROP COLUMN vence"
    )
    op.execute("""DO $$ DECLARE emp record; candidate text; BEGIN
    FOR emp IN SELECT u.id FROM public.usuarios u JOIN public.empleados e ON e.usuario_id=u.id WHERE u.username IS NULL AND u.rol_id=2 ORDER BY u.id LOOP
      candidate:='empleado.'||emp.id;
      WHILE EXISTS(SELECT 1 FROM public.usuarios WHERE lower(username)=candidate) LOOP candidate:=candidate||'x'; END LOOP;
      UPDATE public.usuarios SET username=candidate WHERE id=emp.id;
    END LOOP; END $$""")
    op.execute("""CREATE TABLE gestion_interna.domicilios_cliente (
	id BIGSERIAL NOT NULL, 
	cliente_id BIGINT NOT NULL, 
	datos JSON NOT NULL, 
	predeterminada BOOLEAN NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(cliente_id) REFERENCES clientes (id)
)""")
    op.execute(
        """CREATE UNIQUE INDEX uq_domicilio_principal ON gestion_interna.domicilios_cliente (cliente_id) WHERE predeterminada"""
    )
    op.execute("REVOKE ALL ON gestion_interna.domicilios_cliente FROM PUBLIC")
    op.execute("""DO $$ DECLARE r text; BEGIN FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
    IF EXISTS(SELECT FROM pg_roles WHERE rolname=r) THEN EXECUTE format('REVOKE ALL ON gestion_interna.domicilios_cliente FROM %I',r); END IF; END LOOP; END $$""")
    op.execute("""CREATE TABLE gestion_interna.configuracion_reparto (
	sucursal_id BIGINT NOT NULL, 
	datos JSON NOT NULL, 
	PRIMARY KEY (sucursal_id), 
	FOREIGN KEY(sucursal_id) REFERENCES sucursales (id)
)""")
    op.execute("REVOKE ALL ON gestion_interna.configuracion_reparto FROM PUBLIC")
    op.execute("""DO $$ DECLARE r text; BEGIN FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
    IF EXISTS(SELECT FROM pg_roles WHERE rolname=r) THEN EXECUTE format('REVOKE ALL ON gestion_interna.configuracion_reparto FROM %I',r); END IF; END LOOP; END $$""")
    op.execute("""CREATE TABLE gestion_interna.cotizaciones_movil (
	id BIGSERIAL NOT NULL, 
	cliente_id BIGINT NOT NULL, 
	solicitud JSON NOT NULL, 
	oferta JSON NOT NULL, 
	vence TIMESTAMP WITH TIME ZONE NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(cliente_id) REFERENCES clientes (id)
)""")
    op.execute("REVOKE ALL ON gestion_interna.cotizaciones_movil FROM PUBLIC")
    op.execute("""DO $$ DECLARE r text; BEGIN FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
    IF EXISTS(SELECT FROM pg_roles WHERE rolname=r) THEN EXECUTE format('REVOKE ALL ON gestion_interna.cotizaciones_movil FROM %I',r); END IF; END LOOP; END $$""")
    op.execute("""CREATE TABLE gestion_interna.cumplimiento_pedido (
	pedido_id BIGINT NOT NULL, 
	cotizacion_id BIGINT NOT NULL, 
	repartidor BIGINT, 
	fase VARCHAR(24) NOT NULL, 
	recibido NUMERIC(12, 2), 
	cambio NUMERIC(12, 2), 
	efectivo_pendiente BOOLEAN DEFAULT false NOT NULL, 
	PRIMARY KEY (pedido_id), 
	FOREIGN KEY(pedido_id) REFERENCES pedidos (id), 
	UNIQUE (cotizacion_id), 
	FOREIGN KEY(cotizacion_id) REFERENCES gestion_interna.cotizaciones_movil (id), 
	FOREIGN KEY(repartidor) REFERENCES empleados (id)
)""")
    op.execute("REVOKE ALL ON gestion_interna.cumplimiento_pedido FROM PUBLIC")
    op.execute("""DO $$ DECLARE r text; BEGIN FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
    IF EXISTS(SELECT FROM pg_roles WHERE rolname=r) THEN EXECUTE format('REVOKE ALL ON gestion_interna.cumplimiento_pedido FROM %I',r); END IF; END LOOP; END $$""")

    op.execute("""CREATE TABLE gestion_interna.abonos_spei_movil (
      referencia varchar(255) PRIMARY KEY, pago_id bigint NOT NULL UNIQUE REFERENCES public.pagos(id))""")
    op.execute("""REVOKE ALL ON gestion_interna.abonos_spei_movil FROM PUBLIC""")
    op.execute("""DO $$ DECLARE r text; BEGIN FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
    IF EXISTS(SELECT FROM pg_roles WHERE rolname=r) THEN EXECUTE format('REVOKE ALL ON gestion_interna.abonos_spei_movil FROM %I',r); END IF; END LOOP; END $$""")


def downgrade():
    raise RuntimeError("Restaurar respaldo para preservar pedidos y domicilios")
