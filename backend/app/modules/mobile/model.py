from sqlalchemy import (
    Table,
    Column,
    JSON,
    String,
    Boolean,
    DateTime,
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

spei_evidence = Table(
    "abonos_spei_movil",
    meta,
    Column("referencia", String(255), primary_key=True),
    ref("pago_id", Payment.id, unique=True),
)
