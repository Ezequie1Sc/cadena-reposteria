"""Esquema interno del POS, versión 1. Las migraciones posteriores son aditivas."""

from sqlalchemy import (
    JSON,
    BigInteger,
    Boolean,
    CheckConstraint,
    Column,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    Numeric,
    String,
    Table,
    UniqueConstraint,
    func,
    text,
)

from app.modules.auth.access_model import PrivateBase
from app.modules.branches.model import Branch
from app.modules.employees.model import Employee
from app.modules.products.model import Product
from app.modules.sales.model import Sale
from app.modules.users.model import User

meta = PrivateBase.metadata
number = BigInteger().with_variant(Integer, "sqlite")
amount = Numeric(12, 2)


def ident():
    return Column("id", number, primary_key=True)


def ref(name, target, **kwargs):
    return Column(name, number, ForeignKey(target), nullable=False, **kwargs)


def stamp(name):
    return Column(
        name, DateTime(timezone=True), nullable=False, server_default=func.now()
    )


access = Table(
    "acceso_empleado_pos",
    meta,
    ref("usuario_id", User.id, primary_key=True),
    Column("gestionar_pedidos", Boolean, nullable=False, server_default=text("false")),
    Column("repartir", Boolean, nullable=False, server_default=text("false")),
    Column("suspendido", Boolean, nullable=False, server_default=text("false")),
    Column("baja", Boolean, nullable=False, server_default=text("false")),
    Column("vender", Boolean, nullable=False, server_default=text("false")),
    Column("operar_caja", Boolean, nullable=False, server_default=text("false")),
)
register = Table(
    "cajas",
    meta,
    ident(),
    ref("sucursal_id", Branch.id),
    Column("nombre", String(80), nullable=False),
    UniqueConstraint("sucursal_id", "nombre"),
)
shift = Table(
    "sesiones_caja",
    meta,
    ident(),
    ref("caja_id", register.c.id),
    ref("empleado_id", Employee.id),
    stamp("apertura"),
    Column("cierre", DateTime(timezone=True)),
    Column("fondo", amount, nullable=False),
    Column("contado", amount),
    Column("esperado_cierre", amount),
    CheckConstraint("fondo >= 0 AND (contado IS NULL OR contado >= 0)"),
    CheckConstraint(
        "(cierre IS NULL) = (contado IS NULL) AND (cierre IS NULL) = (esperado_cierre IS NULL)"
    ),
)
for column in ("caja_id", "empleado_id"):
    Index(
        "uq_turno_abierto_" + column,
        shift.c[column],
        unique=True,
        postgresql_where=shift.c.cierre.is_(None),
        sqlite_where=shift.c.cierre.is_(None),
    )
ledger = Table(
    "movimientos_caja",
    meta,
    ident(),
    ref("sesion_id", shift.c.id),
    ref("usuario_id", User.id),
    Column("tipo", String(20), nullable=False),
    Column("importe", amount, nullable=False),
    Column("motivo", String(255)),
    Column("venta_id", number, ForeignKey(Sale.id)),
    stamp("fecha"),
    CheckConstraint(
        "importe > 0 AND tipo IN ('VENTA','INGRESO','RETIRO','DEVOLUCION')"
    ),
)
receipt = Table(
    "cobros_pos",
    meta,
    ref("venta_id", Sale.id, primary_key=True),
    ref("sesion_id", shift.c.id),
    Column("recibido", amount),
    Column("cambio", amount),
    Column("comercio", String(150), nullable=False),
    Column("empleado", String(205), nullable=False),
    Column("sucursal", String(120), nullable=False),
    Column("metodo", String(20), nullable=False),
    Column("referencia", String(255)),
    UniqueConstraint("metodo", "referencia"),
    CheckConstraint(
        "(recibido IS NULL AND cambio IS NULL) OR (recibido IS NOT NULL AND cambio IS NOT NULL AND recibido >= cambio AND cambio >= 0)"
    ),
)
cart = Table(
    "carritos_pos",
    meta,
    ident(),
    ref("sesion_id", shift.c.id),
    Column("contenido", JSON, nullable=False),
    stamp("creacion"),
    Column("estado", String(20), nullable=False, server_default="EN_ESPERA"),
    CheckConstraint("estado IN ('EN_ESPERA','DESCARTADO','EXPIRADO','COBRADO')"),
)
refund = Table(
    "devoluciones_pos",
    meta,
    ident(),
    ref("venta_id", Sale.id),
    ref("sesion_id", shift.c.id),
    ref("usuario_id", User.id),
    stamp("fecha"),
    Column("motivo", String(255), nullable=False),
    Column("importe", amount, nullable=False),
    Column("referencia", String(255)),
    CheckConstraint("importe > 0"),
)
refund_line = Table(
    "detalle_devoluciones_pos",
    meta,
    ref("devolucion_id", refund.c.id, primary_key=True),
    ref("producto_id", Product.id, primary_key=True),
    Column("cantidad", Integer, nullable=False),
    CheckConstraint("cantidad > 0"),
)
tables = [access, register, shift, ledger, receipt, cart, refund, refund_line]
