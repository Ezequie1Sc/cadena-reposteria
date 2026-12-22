"""Agregaciones por cobro confirmado, con devoluciones imputadas al periodo original."""

from sqlalchemy import String, Numeric, case, cast, func, literal, select
from app.modules.branches.model import Branch
from app.modules.products.model import Product
from app.modules.sales.model import Sale, SaleDetail
from app.modules.payments.model import Payment, PaymentMethod
from app.modules.inventory.model import Inventory, InventoryMovement
from app.modules.pos.model import refund, refund_line
from app.shared.commerce import dated


def filtered(stmt, column, dates, branch, column_branch=Sale.sucursal_id):
    stmt = dated(stmt, column, dates)
    if branch is not None:
        stmt = stmt.where(column_branch == branch)
    return stmt


def settlements(dates, branch, *, include_refunded=False):
    """Una fila por venta. Un pago aprobado prevalece sobre intentos reembolsados."""
    states = ["APROBADO", "REEMBOLSADO"] if include_refunded else ["APROBADO"]
    payments = (
        select(
            Payment.venta_id,
            func.max(case((Payment.estado == "APROBADO", Payment.id))).label("approved"),
            func.max(Payment.id).label("last_id"),
        )
        .join(Sale)
        .where(Sale.estado == "CONFIRMADA", Payment.estado.in_(states),
               Payment.moneda == "MXN", Payment.monto == Sale.total)
        .group_by(Payment.venta_id)
        .subquery()
    )
    returned = (
        select(refund.c.venta_id, func.sum(refund.c.importe).label("amount"))
        .group_by(refund.c.venta_id)
        .subquery()
    )
    amount = func.coalesce(returned.c.amount, 0)
    back = case((payments.c.approved.is_(None), Sale.total),
                (amount > Sale.total, Sale.total), else_=amount)
    # Las ventas históricas pueden carecer de marca temporal del pago.
    paid = func.coalesce(Payment.paid_at, Sale.fecha)
    stmt = (
        select(Sale.id, Sale.sucursal_id, Sale.empleado_id, Sale.pedido_id, Sale.tipo,
               Sale.total, Payment.metodo_pago_id, paid.label("paid"),
               back.label("returned"), (Sale.total - back).label("net"))
        .select_from(Sale)
        .join(payments, payments.c.venta_id == Sale.id)
        .join(Payment, Payment.id == func.coalesce(payments.c.approved, payments.c.last_id))
        .outerjoin(returned, returned.c.venta_id == Sale.id)
    )
    return filtered(stmt, paid, dates, branch).subquery()


def with_totals(db, stmt, key, order, limit, offset):
    rows = stmt.subquery()
    sort = [rows.c[key]]
    if order != "grupo":
        sort.insert(0, rows.c.total.desc() if order == "total_desc" else rows.c.total)
    query = select(rows, func.sum(rows.c.total).over().label("total_periodo"))
    return list(db.execute(query.order_by(*sort).limit(limit).offset(offset)).mappings())


def sales_totals(db, dates, branch, group, tz, limit, offset, order="grupo"):
    sales = settlements(dates, branch)
    if group == "sucursal":
        stmt = (
            select(cast(Branch.id, String).label("grupo"),
                   func.count(sales.c.id).label("ventas"),
                   func.coalesce(func.sum(sales.c.net), 0).label("total"))
            .outerjoin(sales, sales.c.sucursal_id == Branch.id)
            .where(Branch.activo.is_(True) | sales.c.id.is_not(None))
            .group_by(Branch.id)
        )
        if branch is not None:
            stmt = stmt.where(Branch.id == branch)
    else:
        if group == "empleado":
            key = func.coalesce(cast(sales.c.empleado_id, String), "EN_LINEA")
        elif db.bind.dialect.name == "postgresql":
            unit = {"dia": "day", "semana": "week", "mes": "month", "anio": "year"}[group]
            key = cast(func.date_trunc(unit, func.timezone(tz, sales.c.paid)), String)
        elif group == "semana":
            key = func.date(sales.c.paid, "-6 days", "weekday 1")
        else:
            formats = {"dia": "%Y-%m-%d", "mes": "%Y-%m", "anio": "%Y"}
            key = func.strftime(formats[group], sales.c.paid)
        stmt = select(key.label("grupo"), func.count().label("ventas"),
                      func.sum(sales.c.net).label("total")).group_by(key)
    return with_totals(db, stmt, "grupo", order, limit, offset)


def top_products(db, dates, branch, limit=20, offset=0, least=False):
    sales = settlements(dates, branch)
    returned = (
        select(refund.c.venta_id, refund_line.c.producto_id,
               func.sum(refund_line.c.cantidad).label("units"))
        .join_from(refund, refund_line)
        .group_by(refund.c.venta_id, refund_line.c.producto_id)
        .subquery()
    )
    units = func.coalesce(returned.c.units, 0)
    remaining = SaleDetail.cantidad - units
    # Mismo redondeo al par que money() en la devolución acumulada del POS.
    numerator = func.round(SaleDetail.subtotal * 100) * units
    cents = func.floor(numerator / SaleDetail.cantidad)
    remainder = numerator - cents * SaleDetail.cantidad
    extra = case((remainder * 2 > SaleDetail.cantidad, 1),
                 (remainder * 2 == SaleDetail.cantidad, cents % 2), else_=0)
    net = SaleDetail.subtotal - (cents + extra) / 100
    totals = (
        select(SaleDetail.producto_id, func.sum(remaining).label("cantidad"),
               func.sum(net).label("total"))
        .join(sales, sales.c.id == SaleDetail.venta_id)
        .outerjoin(returned, (returned.c.venta_id == SaleDetail.venta_id)
                   & (returned.c.producto_id == SaleDetail.producto_id))
        .where(remaining > 0)
        .group_by(SaleDetail.producto_id)
        .subquery()
    )
    quantity = func.coalesce(totals.c.cantidad, 0)
    stmt = (
        select(Product.id.label("producto_id"), quantity.label("cantidad"),
               cast(func.coalesce(totals.c.total, 0), Numeric(24, 2)).label("total"))
        .outerjoin(totals, totals.c.producto_id == Product.id)
    )
    if least:
        stock = select(Inventory.id).where(Inventory.producto_id == Product.id)
        if branch is not None:
            stock = stock.where(Inventory.sucursal_id == branch)
        stmt = stmt.where(stock.exists() | totals.c.producto_id.is_not(None))
    else:
        stmt = stmt.where(quantity > 0)
    rows = stmt.subquery()
    query = (select(rows, func.sum(rows.c.total).over().label("total_periodo"))
             .order_by(rows.c.cantidad if least else rows.c.cantidad.desc(), rows.c.producto_id))
    return list(db.execute(query.limit(limit).offset(offset)).mappings())


def payment_totals(db, dates, branch, confirmed_only, limit, offset):
    if confirmed_only:
        sales = settlements(dates, branch)
        stmt = (
            select(literal("APROBADO").label("estado"), PaymentMethod.codigo.label("metodo"),
                   sales.c.sucursal_id, func.count().label("pagos"),
                   func.sum(sales.c.net).label("total"))
            .join_from(sales, PaymentMethod, PaymentMethod.id == sales.c.metodo_pago_id)
            .group_by(sales.c.sucursal_id, PaymentMethod.codigo)
            .order_by(sales.c.sucursal_id, PaymentMethod.codigo)
        )
    else:
        stmt = (select(Payment.estado, PaymentMethod.codigo.label("metodo"),
                       Sale.sucursal_id, func.count().label("pagos"),
                       func.sum(Payment.monto).label("total"))
                .join_from(Payment, Sale)
                .join(PaymentMethod, PaymentMethod.id == Payment.metodo_pago_id)
                .group_by(Payment.estado, PaymentMethod.codigo, Sale.sucursal_id)
                .order_by(Sale.sucursal_id, Payment.estado, PaymentMethod.codigo))
        stmt = filtered(stmt, Payment.created_at, dates, branch)
    return list(db.execute(stmt.limit(limit).offset(offset)).mappings())


def stock(db, branch, low, limit, offset):
    stmt = select(Inventory).order_by(Inventory.sucursal_id, Inventory.producto_id)
    if branch:
        stmt = stmt.where(Inventory.sucursal_id == branch)
    if low:
        stmt = stmt.where(Inventory.cantidad <= Inventory.stock_minimo)
    return list(db.scalars(stmt.limit(limit).offset(offset)))


def movements(db, dates, branch, kind, limit, offset):
    stmt = select(InventoryMovement).join(Inventory)
    stmt = filtered(
        stmt, InventoryMovement.created_at, dates, branch, Inventory.sucursal_id
    )
    if kind:
        stmt = stmt.where(InventoryMovement.tipo == kind)
    return list(
        db.scalars(
            stmt.order_by(InventoryMovement.id.desc()).limit(limit).offset(offset)
        )
    )
