"""Materializa las autorizaciones históricas y distingue el origen de la auditoría."""

from alembic import op

revision = "d32000100001"
down_revision = "d31000100001"
branch_labels = depends_on = None


def upgrade():
    op.execute("""INSERT INTO gestion_interna.acceso_empleado_pos(usuario_id,vender,operar_caja,gestionar_pedidos,repartir)
        SELECT u.id,true,true,true,false FROM public.usuarios u JOIN public.empleados e ON e.usuario_id=u.id
        WHERE u.rol_id=2 ON CONFLICT(usuario_id) DO NOTHING""")
    for permission in ("vender", "operar_caja", "gestionar_pedidos"):
        op.execute(
            f"ALTER TABLE gestion_interna.acceso_empleado_pos ALTER COLUMN {permission} SET DEFAULT false"
        )
    op.execute("""ALTER TABLE public.historial_comercial ADD COLUMN origen varchar(8) NOT NULL DEFAULT 'USUARIO',
        ALTER COLUMN usuario_id DROP NOT NULL, ADD CONSTRAINT ck_historial_origen CHECK
        ((origen='USUARIO' AND usuario_id IS NOT NULL) OR (origen='SISTEMA' AND usuario_id IS NULL))""")
    op.execute(
        "CREATE INDEX ix_repartidor_pendiente ON gestion_interna.cumplimiento_pedido(repartidor,pedido_id) WHERE repartidor IS NOT NULL"
    )
    op.execute(
        "CREATE INDEX ix_domicilios_cliente ON gestion_interna.domicilios_cliente(cliente_id,id)"
    )


def downgrade():
    raise RuntimeError(
        "Restaurar respaldo para preservar permisos y eventos de sistema"
    )
