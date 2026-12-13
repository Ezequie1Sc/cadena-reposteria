from sqlalchemy import (
    Table,
    Column,
    JSON,
    String,
    Boolean,
    DateTime,
    func,
    ForeignKey,
    Index,
    text,
)
from app.modules.pos.model import meta, ident, ref, number, amount
from app.modules.branches.model import Branch
from app.modules.customers.model import Customer
from app.modules.orders.model import Order
from app.modules.employees.model import Employee

address = Table(
    "domicilios_cliente",
    meta,
    ident(),
    ref("cliente_id", Customer.id),
    Column("datos", JSON, nullable=False),
    Column("predeterminada", Boolean, nullable=False),
)
Index(
    "uq_domicilio_principal",
    address.c.cliente_id,
    unique=True,
    postgresql_where=address.c.predeterminada,
    sqlite_where=address.c.predeterminada,
)
policy = Table(
    "configuracion_reparto",
    meta,
    ref("sucursal_id", Branch.id, primary_key=True),
    Column("datos", JSON, nullable=False),
)
quote = Table(
    "cotizaciones_movil",
    meta,
    ident(),
    ref("cliente_id", Customer.id),
    Column("solicitud", JSON, nullable=False),
    Column("oferta", JSON, nullable=False),
    Column("vence", DateTime(timezone=True), nullable=False),
)
dispatch = Table(
    "cumplimiento_pedido",
    meta,
    ref("pedido_id", Order.id, primary_key=True),
    ref("cotizacion_id", quote.c.id, unique=True),
    Column("repartidor", number, ForeignKey(Employee.id)),
    Column("fase", String(24), nullable=False),
    Column("recibido", amount),
    Column("cambio", amount),
    Column("efectivo_pendiente", Boolean, nullable=False, server_default=text("false")),
)
tables = [address, policy, quote, dispatch]

from app.modules.payments.model import Payment
from app.modules.users.model import User

mp_attempt = Table(
    "intentos_mp", meta,
    Column("producto", String(20), nullable=False, server_default="CHECKOUT_PRO"),
    ref("pago_id", Payment.id, primary_key=True),
    Column("referencia", String(64), nullable=False, unique=True),
    Column("preferencia", String(160), unique=True),
    Column("orden_externa", String(64), unique=True),
    Column("clave_orden", String(36), unique=True),
    Column("solicitud_orden", JSON(none_as_null=True)),
    Column("checkout_url", String(2048)),
    Column("estado", String(32), nullable=False),
    Column("actualizado", DateTime(timezone=True)),
)

mp_event = Table(
    "eventos_mp", meta,
    Column("pago_externo", String(64), primary_key=True),
    Column("version", DateTime(timezone=True), primary_key=True),
    Column("estado", String(32), nullable=False),
    Column("resultado", String(40), nullable=False),
    Column("moneda", String(3), nullable=False),
    Column("monto", amount, nullable=False),
    Column("reembolsado", amount, nullable=False),
    Column("pago_id", number, ForeignKey(Payment.id), index=True),
    Column("resuelto_por", number, ForeignKey(User.id)),
    Column("resolucion", String(200)),
    Column("resuelto_at", DateTime(timezone=True)),
)

spei_evidence = Table(
    "abonos_spei_movil",
    meta,
    Column("referencia", String(255), primary_key=True),
    ref("pago_id", Payment.id, unique=True),
)

mp_keys = Table(
    "claves_mp", meta,
    Column("clave", String(100), primary_key=True),
    Column("usuario_id", number, ForeignKey(User.id), nullable=False),
    Column("pedido_id", number, ForeignKey(Order.id)),
    Column("contexto", String(64), nullable=False),
    Column("cerrada", Boolean, nullable=False),
    Column("huella", String(64), unique=True),
    Column("creada", DateTime(timezone=True), nullable=False, server_default=func.now()),
)
