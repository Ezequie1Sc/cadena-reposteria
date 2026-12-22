from sqlalchemy import select, update
from fastapi import HTTPException
from app.core.permissions import RoleID, scope_branch
from app.modules.staff.service import granted, access_row
from app.modules.employees.model import Employee
from app.modules.users.model import User
from app.modules.orders.model import Order
from app.modules.sales.model import Sale
from app.modules.invoices.repository import order_billing
from app.modules.payments.model import Payment, PaymentMethod
from app.modules.tickets.model import Ticket
from app.modules.pos.model import ledger
from app.modules.pos.service import session_row, add
from app.shared.commerce import (
    atomic,
    expired,
    utcnow,
    money,
    record,
    CancelRequest,
    own_customer,
)
from app.shared.commerce_models import CommercialEvent
from .model import dispatch, quote


def permit(db, actor, permission):
    if actor.rol_id == RoleID.ADMINISTRADOR:
        return None
    branch = scope_branch(db, actor, None)
    if permission not in granted(access_row(actor)):
        raise HTTPException(403, "Permiso operativo insuficiente")
    return branch


def info(db, oid):
    return (
        db.execute(
            select(dispatch, quote.c.oferta)
            .join(quote)
            .where(dispatch.c.pedido_id == oid)
        )
        .mappings()
        .first()
    )


def event(db, actor, oid, old, new, reason=None):
    db.add(
        CommercialEvent(
            recurso="REPARTO",
            recurso_id=oid,
            usuario_id=actor.id if actor else None,
            origen="USUARIO" if actor else "SISTEMA",
            anterior=old,
            estado=new,
            motivo=reason,
        )
    )


def load(db, oid):
    order = db.scalar(
        select(Order)
        .where(Order.id == oid)
        .with_for_update()
        .execution_options(populate_existing=True)
    )
    sale = db.scalar(
        select(Sale)
        .where(Sale.pedido_id == oid)
        .with_for_update()
        .execution_options(populate_existing=True)
    )
    mobile = info(db, oid)
    if not mobile or not sale:
        raise HTTPException(404, "Pedido móvil no encontrado")
    return order, sale, mobile


def ticket(db, sale):
    if not db.scalar(select(Ticket.id).where(Ticket.venta_id == sale.id)):
        db.add(Ticket(venta_id=sale.id, numero_ticket=f"MOV-{sale.id:08d}"))


@atomic
def assign(db, actor, oid, eid):
    branch = permit(db, actor, "gestionar_pedidos")
    emp = db.scalar(
        select(Employee)
        .where(Employee.id == eid, Employee.activo)
        .with_for_update(read=True)
    )
    order, sale, row = load(db, oid)
    if branch and branch != order.sucursal_id:
        raise HTTPException(403, "Sucursal no autorizada")
    if row["oferta"]["modalidad"] != "DOMICILIO" or row["fase"] in {
        "ENTREGADO",
        "CANCELADO",
    }:
        raise HTTPException(409, "Entrega no asignable")
    if not emp or emp.sucursal_id != order.sucursal_id:
        raise HTTPException(409, "Repartidor no disponible")
    user = db.get(User, emp.usuario_id)
    if (
        not user.activo
        or user.rol_id != RoleID.EMPLEADO
        or "repartir" not in granted(access_row(user))
    ):
        raise HTTPException(409, "Empleado sin permiso de reparto")
    db.execute(
        update(dispatch).where(dispatch.c.pedido_id == oid).values(repartidor=eid)
    )
    event(
        db,
        actor,
        oid,
        row["fase"],
        row["fase"],
        f"Asignación {row['repartidor']} a {eid}",
    )
    return {"pedido_id": oid, "repartidor_id": eid}


@atomic
def transition(db, actor, oid, data, courier=False):
    branch = permit(db, actor, "repartir" if courier else "gestionar_pedidos")
    order, sale, row = load(db, oid)
    if branch and branch != order.sucursal_id:
        raise HTTPException(403, "Sucursal no autorizada")
    old = row["fase"]
    dest = data.estado
    delivery = row["oferta"]["modalidad"] == "DOMICILIO"
    cod = row["oferta"]["metodo"] == "CONTRA_ENTREGA"
    ready = "LISTO_PARA_ENVIO" if delivery else "LISTO_PARA_RECOGER"
    if courier:
        emp = db.scalar(
            select(Employee).where(Employee.usuario_id == actor.id, Employee.activo)
        )
        if not emp or emp.id != row["repartidor"]:
            raise HTTPException(404, "Entrega no asignada")
        valid = delivery and (old, dest) in {
            (ready, "EN_CAMINO"),
            ("ENTREGA_FALLIDA", "EN_CAMINO"),
            ("EN_CAMINO", "ENTREGADO"),
            ("EN_CAMINO", "ENTREGA_FALLIDA"),
        }
    else:
        valid = (old, dest) in {
            ("RECIBIDO", "CONFIRMADO"),
            ("CONFIRMADO", "PREPARANDO"),
            ("PREPARANDO", ready),
        } or (not delivery and (old, dest) == (ready, "ENTREGADO"))
        if dest == "CANCELADO" and old not in {"ENTREGADO", "CANCELADO"}:
            if not data.motivo:
                raise HTTPException(422, "Se requiere motivo")
            from app.modules.sales.service import cancel_locked

            cancel_locked(db, actor, sale, CancelRequest(motivo=data.motivo))
            return {"estado": "CANCELADO"}
    if not valid or sale.estado == "CANCELADA":
        raise HTTPException(409, "Transición no permitida")
    if row["oferta"]["metodo"] == "MERCADO_PAGO" and not db.scalar(
        select(Payment.id).where(Payment.venta_id == sale.id, Payment.proveedor == "MERCADO_PAGO",
                                 Payment.estado == "APROBADO")
    ):
        raise HTTPException(409, "Pago electrónico pendiente de conciliación")
    if old == "RECIBIDO" and expired(sale.vence_at):
        raise HTTPException(409, "Reserva vencida")
    if not cod and sale.estado != "CONFIRMADA":
        raise HTTPException(409, "Pago pendiente de verificación")
    if dest == "ENTREGA_FALLIDA" and not data.motivo:
        raise HTTPException(422, "Indica motivo de incidencia")
    changes = {"fase": dest}
    cashback = None
    if cod and dest == "ENTREGADO":
        if data.efectivo_recibido is None or data.efectivo_recibido < sale.total:
            raise HTTPException(409, "Registra el efectivo recibido suficiente")
        cashback = money(data.efectivo_recibido - sale.total)
        method = db.scalar(
            select(PaymentMethod.id).where(
                PaymentMethod.codigo == "EFECTIVO", PaymentMethod.activo
            )
        )
        if not method:
            raise HTTPException(409, "Efectivo deshabilitado")
        pay = Payment(
            venta_id=sale.id,
            metodo_pago_id=method,
            monto=sale.total,
            estado="APROBADO",
            confirmado_por=actor.id,
            paid_at=utcnow(),
        )
        db.add(pay)
        db.flush()
        record(db, "PAGO", pay, actor, reason="Efectivo recibido en domicilio")
        changes.update(
            efectivo_pendiente=True, recibido=data.efectivo_recibido, cambio=cashback
        )
        sale.estado = "CONFIRMADA"
        record(db, "VENTA", sale, actor, "PENDIENTE")
        ticket(db, sale)
    elif data.efectivo_recibido is not None:
        raise HTTPException(422, "Efectivo fuera de contra entrega")
    if dest == "CONFIRMADO":
        sale.vence_at = None
    order.estado = (
        dest if dest in {"CONFIRMADO", "PREPARANDO", "ENTREGADO"} else "LISTO"
    )
    db.execute(update(dispatch).where(dispatch.c.pedido_id == oid).values(**changes))
    event(db, actor, oid, old, dest, data.motivo)
    return {"estado": dest, "cambio": cashback}


@atomic
def reconcile(db, actor, oid, sid, reference):
    shift = session_row(db, sid, actor, admin=True)
    order, sale, row = load(db, oid)
    if shift["sucursal_id"] != order.sucursal_id or not row["efectivo_pendiente"]:
        raise HTTPException(409, "Cobro no conciliable")
    add(
        db,
        ledger,
        sesion_id=sid,
        usuario_id=actor.id,
        tipo="INGRESO",
        importe=sale.total,
        motivo=reference,
        venta_id=sale.id,
    )
    db.execute(
        update(dispatch)
        .where(dispatch.c.pedido_id == oid)
        .values(efectivo_pendiente=False)
    )
    event(db, actor, oid, "ENTREGADO", "ENTREGADO", "Conciliación " + reference)
    return {"conciliado": True, "importe": sale.total}


def tracking(db, oid, actor, courier=False):
    row = info(db, oid)
    order = db.get(Order, oid)
    if not row or not order:
        raise HTTPException(404, "Pedido móvil no encontrado")
    if actor.rol_id == RoleID.CLIENTE:
        if order.cliente_id != own_customer(db, actor).id:
            raise HTTPException(404, "Pedido no encontrado")
    else:
        branch = permit(db, actor, "repartir" if courier else "gestionar_pedidos")
        if branch and branch != order.sucursal_id:
            raise HTTPException(403, "Sucursal no autorizada")
        if courier and not db.scalar(
            select(Employee.id).where(
                Employee.id == row["repartidor"], Employee.usuario_id == actor.id
            )
        ):
            raise HTTPException(404, "Entrega no asignada")
    sale = db.scalar(select(Sale).where(Sale.pedido_id == oid))
    payment = db.scalar(
        select(Payment.estado)
        .where(Payment.venta_id == sale.id)
        .order_by(Payment.id.desc())
        .limit(1)
    )
    events = (
        db.execute(
            select(CommercialEvent.estado, CommercialEvent.created_at)
            .where(
                CommercialEvent.recurso == "REPARTO", CommercialEvent.recurso_id == oid
            )
            .order_by(CommercialEvent.id)
        )
        .mappings()
        .all()
    )
    return {
        **row["oferta"],
        "pedido_id": oid,
        "folio": order.numero_pedido,
        "estado": row["fase"],
        "estado_pago": payment or "SIN_PAGO",
        "facturacion": order_billing(db, sale, order) if actor.rol_id == RoleID.CLIENTE else None,
        "ticket_id": db.scalar(select(Ticket.id).where(Ticket.venta_id == sale.id)),
        "historial": events,
        "cambio": row["cambio"],
    }


def tracking_page(db, scoped_ids, limit, offset, *, descending):
    ordering = Order.id.desc() if descending else Order.id
    page = scoped_ids.order_by(ordering).limit(limit).offset(offset).subquery()
    payment = (
        select(Payment.estado)
        .where(Payment.venta_id == Sale.id)
        .order_by(Payment.id.desc())
        .limit(1)
        .scalar_subquery()
    )
    stmt = (
        select(
            Order.id,
            Order.numero_pedido,
            dispatch.c.fase,
            dispatch.c.cambio,
            quote.c.oferta,
            payment,
            Ticket.id,
        )
        .select_from(page)
        .join(Order, Order.id == page.c.pedido_id)
        .join(dispatch, dispatch.c.pedido_id == Order.id)
        .join(quote)
        .outerjoin(Sale, Sale.pedido_id == Order.id)
        .outerjoin(Ticket, Ticket.venta_id == Sale.id)
        .order_by(ordering)
    )
    result = {}
    for oid, folio, phase, change, offer, status, ticket_id in db.execute(stmt):
        result[oid] = dict(
            **offer,
            pedido_id=oid,
            folio=folio,
            estado=phase,
            cambio=change,
            estado_pago=status or "SIN_PAGO",
            ticket_id=ticket_id,
            historial=[],
        )
    if result:
        events = (
            select(
                CommercialEvent.recurso_id,
                CommercialEvent.estado,
                CommercialEvent.created_at,
            )
            .where(
                CommercialEvent.recurso == "REPARTO",
                CommercialEvent.recurso_id.in_(result),
            )
            .order_by(CommercialEvent.id)
        )
        for oid, state, when in db.execute(events):
            result[oid]["historial"].append({"estado": state, "created_at": when})
    return list(result.values())
