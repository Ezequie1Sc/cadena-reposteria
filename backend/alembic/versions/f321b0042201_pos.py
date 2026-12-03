"""POS de sucursal. Conserva todas las filas históricas."""

from alembic import op

revision = "f321b0042201"
down_revision = "ca41d72b8610"
branch_labels = depends_on = None


def upgrade():
    op.execute(
        "ALTER TABLE inventarios ADD COLUMN IF NOT EXISTS asignado boolean NOT NULL DEFAULT true"
    )
    op.execute("ALTER TABLE productos ADD COLUMN codigo_barras varchar(64) UNIQUE")
    op.execute("""CREATE TABLE gestion_interna.acceso_empleado_pos (
	usuario_id BIGINT NOT NULL, 
	temporal_hash VARCHAR, 
	vence TIMESTAMP WITH TIME ZONE, 
	suspendido BOOLEAN DEFAULT false NOT NULL, 
	baja BOOLEAN DEFAULT false NOT NULL, 
	vender BOOLEAN DEFAULT true NOT NULL, 
	operar_caja BOOLEAN DEFAULT true NOT NULL, 
	PRIMARY KEY (usuario_id), 
	FOREIGN KEY(usuario_id) REFERENCES usuarios (id)
)""")
    op.execute("""CREATE TABLE gestion_interna.cajas (
	id BIGSERIAL NOT NULL, 
	sucursal_id BIGINT NOT NULL, 
	nombre VARCHAR(80) NOT NULL, 
	PRIMARY KEY (id), 
	UNIQUE (sucursal_id, nombre), 
	FOREIGN KEY(sucursal_id) REFERENCES sucursales (id)
)""")
    op.execute("""CREATE TABLE gestion_interna.sesiones_caja (
	id BIGSERIAL NOT NULL, 
	caja_id BIGINT NOT NULL, 
	empleado_id BIGINT NOT NULL, 
	apertura TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL, 
	cierre TIMESTAMP WITH TIME ZONE, 
	fondo NUMERIC(12, 2) NOT NULL, 
	contado NUMERIC(12, 2), 
	esperado_cierre NUMERIC(12, 2), 
	PRIMARY KEY (id), 
	CHECK (fondo >= 0 AND (contado IS NULL OR contado >= 0)), 
	CHECK ((cierre IS NULL) = (contado IS NULL) AND (cierre IS NULL) = (esperado_cierre IS NULL)), 
	FOREIGN KEY(caja_id) REFERENCES gestion_interna.cajas (id), 
	FOREIGN KEY(empleado_id) REFERENCES empleados (id)
)""")
    op.execute(
        """CREATE UNIQUE INDEX uq_turno_abierto_caja_id ON gestion_interna.sesiones_caja (caja_id) WHERE cierre IS NULL"""
    )
    op.execute(
        """CREATE UNIQUE INDEX uq_turno_abierto_empleado_id ON gestion_interna.sesiones_caja (empleado_id) WHERE cierre IS NULL"""
    )
    op.execute("""CREATE TABLE gestion_interna.movimientos_caja (
	id BIGSERIAL NOT NULL, 
	sesion_id BIGINT NOT NULL, 
	usuario_id BIGINT NOT NULL, 
	tipo VARCHAR(20) NOT NULL, 
	importe NUMERIC(12, 2) NOT NULL, 
	motivo VARCHAR(255), 
	venta_id BIGINT, 
	fecha TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL, 
	PRIMARY KEY (id), 
	CHECK (importe > 0 AND tipo IN ('VENTA','INGRESO','RETIRO','DEVOLUCION')), 
	FOREIGN KEY(sesion_id) REFERENCES gestion_interna.sesiones_caja (id), 
	FOREIGN KEY(usuario_id) REFERENCES usuarios (id), 
	FOREIGN KEY(venta_id) REFERENCES ventas (id)
)""")
    op.execute("""CREATE TABLE gestion_interna.cobros_pos (
	venta_id BIGINT NOT NULL, 
	sesion_id BIGINT NOT NULL, 
	recibido NUMERIC(12, 2), 
	cambio NUMERIC(12, 2), 
	comercio VARCHAR(150) NOT NULL, 
	empleado VARCHAR(205) NOT NULL, 
	sucursal VARCHAR(120) NOT NULL, 
	metodo VARCHAR(20) NOT NULL, 
	referencia VARCHAR(255), 
	PRIMARY KEY (venta_id), 
	UNIQUE (metodo, referencia), 
	CHECK ((recibido IS NULL AND cambio IS NULL) OR (recibido IS NOT NULL AND cambio IS NOT NULL AND recibido >= cambio AND cambio >= 0)), 
	FOREIGN KEY(venta_id) REFERENCES ventas (id), 
	FOREIGN KEY(sesion_id) REFERENCES gestion_interna.sesiones_caja (id)
)""")
    op.execute("""CREATE TABLE gestion_interna.carritos_pos (
	id BIGSERIAL NOT NULL, 
	sesion_id BIGINT NOT NULL, 
	contenido JSON NOT NULL, 
	creacion TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL, 
	estado VARCHAR(20) DEFAULT 'EN_ESPERA' NOT NULL, 
	PRIMARY KEY (id), 
	CHECK (estado IN ('EN_ESPERA','DESCARTADO','EXPIRADO','COBRADO')), 
	FOREIGN KEY(sesion_id) REFERENCES gestion_interna.sesiones_caja (id)
)""")
    op.execute("""CREATE TABLE gestion_interna.devoluciones_pos (
	id BIGSERIAL NOT NULL, 
	venta_id BIGINT NOT NULL, 
	sesion_id BIGINT NOT NULL, 
	usuario_id BIGINT NOT NULL, 
	fecha TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL, 
	motivo VARCHAR(255) NOT NULL, 
	importe NUMERIC(12, 2) NOT NULL, 
	referencia VARCHAR(255), 
	PRIMARY KEY (id), 
	CHECK (importe > 0), 
	FOREIGN KEY(venta_id) REFERENCES ventas (id), 
	FOREIGN KEY(sesion_id) REFERENCES gestion_interna.sesiones_caja (id), 
	FOREIGN KEY(usuario_id) REFERENCES usuarios (id)
)""")
    op.execute("""CREATE TABLE gestion_interna.detalle_devoluciones_pos (
	devolucion_id BIGINT NOT NULL, 
	producto_id BIGINT NOT NULL, 
	cantidad INTEGER NOT NULL, 
	PRIMARY KEY (devolucion_id, producto_id), 
	CHECK (cantidad > 0), 
	FOREIGN KEY(devolucion_id) REFERENCES gestion_interna.devoluciones_pos (id), 
	FOREIGN KEY(producto_id) REFERENCES productos (id)
)""")
    op.execute("REVOKE ALL ON ALL TABLES IN SCHEMA gestion_interna FROM PUBLIC")
    op.execute("""DO $$ DECLARE r text; BEGIN
    FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
    IF EXISTS(SELECT FROM pg_roles WHERE rolname=r) THEN
      EXECUTE format('REVOKE ALL ON ALL TABLES IN SCHEMA gestion_interna FROM %I',r);
    END IF; END LOOP; END $$""")

    op.execute("""DO $$ DECLARE r text; tab text; cols text; BEGIN
    FOREACH r IN ARRAY ARRAY['PUBLIC','anon','authenticated'] LOOP
      IF r='PUBLIC' OR EXISTS(SELECT FROM pg_roles WHERE rolname=r) THEN
        FOREACH tab IN ARRAY ARRAY['inventarios','movimientos_inventario','ventas','detalle_ventas','pagos','tickets','historial_comercial','operaciones_idempotentes'] LOOP
          SELECT string_agg(quote_ident(column_name),',') INTO cols FROM information_schema.columns
            WHERE table_schema='public' AND table_name=tab;
          EXECUTE format('REVOKE INSERT,UPDATE,DELETE,TRUNCATE,TRIGGER,REFERENCES ON public.%I FROM %s',tab, r);
          EXECUTE format('REVOKE INSERT (%1$s),UPDATE (%1$s),REFERENCES (%1$s) ON public.%2$I FROM %3$s',cols,tab,r);
        END LOOP;
      END IF;
    END LOOP; END $$""")
    install_guards()


def downgrade():
    raise RuntimeError(
        "La reversión eliminaría registros de caja. Restaure una copia verificada."
    )


def install_guards():
    op.execute("""
    CREATE FUNCTION gestion_interna.validar_turno_pos() RETURNS trigger
    LANGUAGE plpgsql SET search_path = pg_catalog, public, gestion_interna AS $$
    DECLARE turno record; venta record;
    BEGIN
        SELECT s.cierre, c.sucursal_id, e.usuario_id INTO STRICT turno
          FROM gestion_interna.sesiones_caja s JOIN gestion_interna.cajas c ON c.id=s.caja_id
          JOIN public.empleados e ON e.id=s.empleado_id WHERE s.id=NEW.sesion_id FOR UPDATE OF s;
        IF turno.cierre IS NOT NULL THEN
            RAISE EXCEPTION 'Caja cerrada' USING ERRCODE='23514';
        END IF;
        IF TG_TABLE_NAME='devoluciones_pos' THEN
            SELECT v.total,v.sucursal_id INTO STRICT venta FROM public.ventas v WHERE v.id=NEW.venta_id FOR UPDATE;
            IF venta.sucursal_id<>turno.sucursal_id OR NEW.importe+
              (SELECT coalesce(sum(importe),0) FROM gestion_interna.devoluciones_pos WHERE venta_id=NEW.venta_id)>venta.total THEN
                RAISE EXCEPTION 'Devolución fuera de saldo' USING ERRCODE='23514';
            END IF;
        END IF;
        IF TG_TABLE_NAME='cobros_pos' THEN
            SELECT v.total,v.sucursal_id,v.estado INTO STRICT venta FROM public.ventas v WHERE v.id=NEW.venta_id;
            IF turno.sucursal_id<>venta.sucursal_id OR venta.estado<>'CONFIRMADA'
               OR (NEW.metodo='EFECTIVO' AND (NEW.recibido IS NULL OR NEW.cambio IS NULL OR NEW.recibido-NEW.cambio<>venta.total))
               OR (NEW.metodo<>'EFECTIVO' AND (NEW.recibido IS NOT NULL OR NEW.referencia IS NULL)) THEN
                RAISE EXCEPTION 'Cobro inconsistente' USING ERRCODE='23514';
            END IF;
        END IF;
        RETURN NEW;
    END $$""")
    for table in ("cobros_pos", "movimientos_caja", "devoluciones_pos", "carritos_pos"):
        op.execute(f"""CREATE TRIGGER turno_pos BEFORE INSERT ON gestion_interna.{table}
                    FOR EACH ROW EXECUTE FUNCTION gestion_interna.validar_turno_pos()""")
    op.execute("""
    CREATE FUNCTION gestion_interna.validar_devolucion_pos() RETURNS trigger
    LANGUAGE plpgsql SET search_path = pg_catalog, public, gestion_interna AS $$
    DECLARE vid bigint; vendida integer; devuelta bigint;
    BEGIN
        SELECT venta_id INTO STRICT vid FROM gestion_interna.devoluciones_pos WHERE id=NEW.devolucion_id;
        PERFORM 1 FROM public.ventas WHERE id=vid FOR UPDATE;
        SELECT sum(cantidad) INTO vendida FROM public.detalle_ventas WHERE venta_id=vid AND producto_id=NEW.producto_id;
        SELECT coalesce(sum(d.cantidad),0) INTO devuelta FROM gestion_interna.detalle_devoluciones_pos d
          JOIN gestion_interna.devoluciones_pos r ON r.id=d.devolucion_id WHERE r.venta_id=vid AND d.producto_id=NEW.producto_id;
        IF vendida IS NULL OR devuelta+NEW.cantidad>vendida THEN
            RAISE EXCEPTION 'Cantidad no devolvible' USING ERRCODE='23514';
        END IF;
        RETURN NEW;
    END $$""")
    op.execute("""CREATE TRIGGER cantidades_devolucion BEFORE INSERT ON gestion_interna.detalle_devoluciones_pos
                   FOR EACH ROW EXECUTE FUNCTION gestion_interna.validar_devolucion_pos()""")
