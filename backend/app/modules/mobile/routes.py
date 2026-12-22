from typing import Annotated
from decimal import Decimal
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select, func, case, Numeric
from app.core.auth import DbSession, CurrentUser
from app.core.permissions import StaffUser, AdminUser
from app.modules.orders.customer_routes import ClientUser
from app.modules.inventory.model import Inventory
from app.modules.products.model import Product
from app.modules.branches.model import Branch
from app.modules.orders.model import Order
from app.modules.employees.model import Employee
from app.modules.sales.model import Sale
from app.modules.payments.model import Payment
from app.modules.pos.model import refund
from app.shared.commerce import Key, Limit, Offset, own_customer, Dates, dated
from .schemas import (
    Address,
    Policy,
    Confirm,
    QuoteRequest,
    Assignment,
    Transition,
    Reconciliation,
)
from .routing import get_provider, RoadProvider
from . import service as svc, operations as ops
from .model import address, dispatch, quote

from . import schemas as dto

router = APIRouter(tags=["Comercio móvil"])


@router.get("/mis-domicilios", response_model=list[dto.AddressRow])
def addresses(db: DbSession, actor: ClientUser):
    return (
        db.execute(
            select(address)
            .where(address.c.cliente_id == own_customer(db, actor).id)
            .order_by(address.c.id)
        )
        .mappings()
        .all()
    )


@router.post("/mis-domicilios", status_code=201, response_model=dto.AddressRow)
def create_address(data: Address, db: DbSession, actor: ClientUser):
    return svc.save_address(db, actor, data)


@router.put("/mis-domicilios/{aid}", response_model=dto.AddressRow)
def edit_address(aid: int, data: Address, db: DbSession, actor: ClientUser):
    return svc.save_address(db, actor, data, aid)


@router.delete("/mis-domicilios/{aid}", status_code=204)
def remove_address(aid: int, db: DbSession, actor: ClientUser):
    svc.remove(db, actor, aid)


@router.get("/administracion/sucursales/{bid}/reparto", response_model=Policy)
def get_config(bid: int, db: DbSession, actor: AdminUser):
    if not db.get(Branch, bid):
        raise HTTPException(404, "Sucursal no encontrada")
    return svc.config(db, bid)


@router.put("/administracion/sucursales/{bid}/reparto", response_model=Policy)
def configure(bid: int, data: Policy, db: DbSession, actor: AdminUser):
    return svc.configure(db, actor, bid, data)


@router.get(
    "/movil/sucursales/{bid}/catalogo", response_model=list[dto.ProductAvailable]
)
def catalog(
    bid: int, db: DbSession, actor: ClientUser, limit: Limit = 50, offset: Offset = 0
):
    return (
        db.execute(
            select(
                Product.id,
                Product.nombre,
                Product.precio,
                Product.sku,
                Product.imagen_url,
                Inventory.cantidad,
            )
            .join(Inventory)
            .join(Branch, Branch.id == Inventory.sucursal_id)
            .where(
                Branch.id == bid,
                Branch.activo,
                Inventory.asignado,
                Inventory.cantidad > 0,
                Product.activo,
            )
            .order_by(Product.id)
            .limit(limit)
            .offset(offset)
        )
        .mappings()
        .all()
    )


@router.post("/movil/cotizaciones", status_code=201, response_model=dto.Quotation)
def estimate(
    data: QuoteRequest,
    db: DbSession,
    actor: ClientUser,
    provider: Annotated[RoadProvider, Depends(get_provider)],
):
    return svc.estimate(db, actor, data, provider)


@router.post("/movil/checkout", status_code=201, response_model=dto.OrderId)
def checkout(data: Confirm, db: DbSession, actor: ClientUser, key: Key):
    return svc.checkout(db, actor, data, key)


@router.get("/movil/pedidos", response_model=list[dto.Tracking])
def orders(
    db: DbSession,
    actor: ClientUser,
    activos: bool | None = None,
    limit: Limit = 20,
    offset: Offset = 0,
):
    stmt = (
        select(dispatch.c.pedido_id)
        .join(Order)
        .where(Order.cliente_id == own_customer(db, actor).id)
    )
    if activos is not None:
        closed = dispatch.c.fase.in_(["CANCELADO", "ENTREGADO"])
        stmt = stmt.where(~closed if activos else closed)
    return ops.tracking_page(db, stmt, limit, offset, descending=True)


@router.get("/movil/pedidos/{oid}", response_model=dto.Tracking)
def tracking(oid: int, db: DbSession, actor: CurrentUser):
    return ops.tracking(db, oid, actor)


@router.put("/operacion/pedidos/{oid}/repartidor", response_model=dto.Assigned)
def assign(oid: int, data: Assignment, db: DbSession, actor: StaffUser):
    return ops.assign(db, actor, oid, data.empleado_id)


@router.post("/operacion/pedidos/{oid}/estado", response_model=dto.StateResult)
def advance(oid: int, data: Transition, db: DbSession, actor: StaffUser):
    return ops.transition(db, actor, oid, data)


@router.get("/reparto/asignadas", response_model=list[dto.Tracking])
def assigned(db: DbSession, actor: StaffUser, limit: Limit = 20, offset: Offset = 0):
    branch = ops.permit(db, actor, "repartir")
    stmt = (
        select(dispatch.c.pedido_id)
        .join(Employee, Employee.id == dispatch.c.repartidor)
        .join(Order, Order.id == dispatch.c.pedido_id)
        .where(
            Employee.usuario_id == actor.id,
            Order.sucursal_id == branch,
            dispatch.c.fase.not_in(["CANCELADO", "ENTREGADO"]),
        )
    )
    return ops.tracking_page(db, stmt, limit, offset, descending=False)


@router.post("/reparto/asignadas/{oid}/estado", response_model=dto.StateResult)
def deliver(oid: int, data: Transition, db: DbSession, actor: StaffUser):
    return ops.transition(db, actor, oid, data, True)


@router.post("/operacion/pedidos/{oid}/conciliar/{sid}", response_model=dto.Settlement)
def reconcile(
    oid: int, sid: int, data: Reconciliation, db: DbSession, actor: AdminUser
):
    return ops.reconcile(db, actor, oid, sid, data.referencia)


@router.get("/reportes/canales", response_model=dict[str, dto.Channel])
def channels(
    db: DbSession, actor: AdminUser, dates: Dates, sucursal_id: int | None = None
):
    returned = (
        select(refund.c.venta_id, func.sum(refund.c.importe).label("importe"))
        .group_by(refund.c.venta_id)
        .subquery()
    )
    payments = (
        select(
            Payment.venta_id,
            func.max(case((Payment.estado == "APROBADO", 1), else_=0)).label(
                "approved"
            ),
        )
        .where(Payment.estado.in_(["APROBADO", "REEMBOLSADO"]))
        .group_by(Payment.venta_id)
        .subquery()
    )
    channel = func.coalesce(quote.c.oferta["modalidad"].as_string(), Sale.tipo)
    fee = func.coalesce(quote.c.oferta["envio"].as_string().cast(Numeric(12, 2)), 0)
    back = case(
        (payments.c.approved == 0, Sale.total),
        else_=func.coalesce(returned.c.importe, 0),
    )
    stmt = (
        select(
            channel.label("canal"),
            func.sum(Sale.total - fee).label("productos"),
            func.sum(fee).label("envios"),
            func.sum(back).label("devoluciones"),
            func.sum(Sale.total - back).label("neto"),
        )
        .select_from(Sale)
        .join(payments, payments.c.venta_id == Sale.id)
        .outerjoin(dispatch, dispatch.c.pedido_id == Sale.pedido_id)
        .outerjoin(quote, quote.c.id == dispatch.c.cotizacion_id)
        .outerjoin(returned, returned.c.venta_id == Sale.id)
        .where(Sale.estado == "CONFIRMADA")
        .group_by(channel)
    )
    if sucursal_id is not None:
        stmt = stmt.where(Sale.sucursal_id == sucursal_id)
    return {
        row.canal: row._mapping for row in db.execute(dated(stmt, Sale.fecha, dates))
    }
