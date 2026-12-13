from datetime import timedelta
from decimal import Decimal
from time import monotonic
from zoneinfo import ZoneInfo
from fastapi import HTTPException
from sqlalchemy import select, insert, update, delete
from app.core.config import settings
from app.modules.branches.model import Branch
from app.modules.customers.model import Customer
from app.modules.products.model import Product
from app.modules.inventory.model import Inventory
from app.modules.orders.model import Order
from app.modules.orders.schemas import OrderCreate
from app.modules.orders.service import order_service
from app.modules.sales.service import sale_for_order
from app.modules.payments.model import PaymentMethod
from app.shared.commerce import (
    atomic,
    utcnow,
    expired,
    money,
    own_customer,
    begin_idempotency,
    finish_idempotency,
    record,
)
from .model import address, policy, quote, dispatch
from .schemas import QuoteRequest, Policy


def customer_lock(db, actor):
    cid = db.scalar(
        select(Customer.id)
        .where(Customer.usuario_id == actor.id, Customer.activo)
        .with_for_update()
    )
    if not cid:
        raise HTTPException(403, "Cliente inactivo")
    return cid


def owned(db, cid, aid):
    row = (
        db.execute(
            select(address).where(address.c.cliente_id == cid, address.c.id == aid)
        )
        .mappings()
        .first()
    )
    if not row:
        raise HTTPException(404, "Domicilio no encontrado")
    return row


@atomic
def save_address(db, actor, data, aid=None):
    cid = customer_lock(db, actor)
    if aid:
        owned(db, cid, aid)
    if data.predeterminada:
        db.execute(
            update(address)
            .where(address.c.cliente_id == cid)
            .values(predeterminada=False)
        )
    stmt = (
        update(address).where(address.c.id == aid)
        if aid
        else insert(address).values(cliente_id=cid)
    )
    return (
        db.execute(
            stmt.values(
                datos=data.model_dump(mode="json", exclude={"predeterminada"}),
                predeterminada=data.predeterminada,
            ).returning(*address.c)
        )
        .mappings()
        .one()
    )


@atomic
def remove(db, actor, aid):
    owned(db, customer_lock(db, actor), aid)
    db.execute(delete(address).where(address.c.id == aid))


@atomic
def configure(db, actor, bid, data):
    from app.modules.auth.audit import record_event

    if not db.scalar(select(Branch.id).where(Branch.id == bid).with_for_update()):
        raise HTTPException(404, "Sucursal no encontrada")
    exists = db.scalar(select(policy.c.sucursal_id).where(policy.c.sucursal_id == bid))
    stmt = (
        update(policy).where(policy.c.sucursal_id == bid)
        if exists
        else insert(policy).values(sucursal_id=bid)
    )
    db.execute(stmt.values(datos=data.model_dump(mode="json")))
    record_event(db, actor.id, actor.id, f"CONFIGURACION_REPARTO_{bid}")
    return data


def config(db, bid):
    return Policy.model_validate(
        db.scalar(select(policy.c.datos).where(policy.c.sucursal_id == bid)) or {}
    )


def shipping(cfg, km, subtotal):
    if not cfg.habilitada or (cfg.minimo and subtotal < cfg.minimo):
        return None
    now = utcnow().astimezone(ZoneInfo(cfg.zona_horaria))
    if not any(
        w.dia == now.weekday() and w.inicio <= now.time() < w.fin for w in cfg.horarios
    ):
        return None
    for b in cfg.tarifas:
        if km <= b.hasta:
            return money(
                0
                if cfg.gratis_desde is not None and subtotal >= cfg.gratis_desde
                else b.tarifa
            ), b.model_dump(mode="json")
    return None


def offer(db, branch, data, addr, previous=None, lock_stock=True):
    ids = [item.producto_id for item in data.productos]
    if previous and lock_stock:
        list(
            db.scalars(
                select(Product.id)
                .where(Product.id.in_(ids))
                .order_by(Product.id)
                .with_for_update(read=True)
            )
        )
    stmt = (
        select(Product, Inventory)
        .join(Inventory)
        .where(
            Product.id.in_(ids),
            Product.activo,
            Inventory.asignado,
            Inventory.sucursal_id == branch.id,
        )
        .order_by(Inventory.id)
    )
    if previous and lock_stock:
        stmt = stmt.with_for_update(of=Inventory).execution_options(
            populate_existing=True
        )
    stock = {p.id: (p, i) for p, i in db.execute(stmt)}
    lines = []
    subtotal = money(0)
    for item in data.productos:
        pair = stock.get(item.producto_id)
        if not pair or pair[1].cantidad < item.cantidad:
            return None
        product, inv = pair
        net = money(product.precio * item.cantidad)
        lines.append(
            dict(
                producto_id=product.id,
                nombre=product.nombre,
                cantidad=item.cantidad,
                existencias=inv.cantidad,
                precio_unitario=str(money(product.precio)),
                importe=str(net),
            )
        )
        subtotal += net
    fee = money(0)
    km = origin = band = None
    if addr:
        cfg = config(db, branch.id)
        if (
            not cfg.habilitada
            or branch.latitud is None
            or branch.longitud is None
            or (data.metodo == "CONTRA_ENTREGA" and not cfg.contra_entrega)
        ):
            return None
        origin = [str(branch.latitud), str(branch.longitud)]
        if (
            not previous
            or previous["origen"] != origin
            or previous["domicilio"] != addr
        ):
            return None
        km = Decimal(previous["distancia_km"])
        result = shipping(cfg, km, subtotal)
        if result is None:
            return None
        fee, band = result
    return dict(
        productos=lines,
        sucursal_id=branch.id,
        modalidad=data.modalidad,
        metodo=data.metodo,
        subtotal=str(subtotal),
        descuento="0.00",
        envio=str(fee),
        total=str(money(subtotal + fee)),
        distancia_km=str(km) if km is not None else None,
        domicilio=addr,
        origen=origin,
        tarifa_aplicada=band,
    )


def method_available(db, method, *, actor_id):
    if method == "MERCADO_PAGO" and not (
        settings.mercado_pago_enabled or settings.native_payments_available_for(actor_id)
    ):
        raise HTTPException(409, "Mercado Pago deshabilitado")
    code = "EFECTIVO" if method == "CONTRA_ENTREGA" else method
    if not db.scalar(
        select(PaymentMethod.id)
        .where(PaymentMethod.codigo == code, PaymentMethod.activo)
        .with_for_update(read=True)
    ):
        raise HTTPException(409, "Método no disponible")


@atomic
def estimate(db, actor, data, provider):
    cid = own_customer(db, actor).id
    method_available(db, data.metodo, actor_id=actor.id)
    addr = owned(db, cid, data.domicilio_id)["datos"] if data.domicilio_id else None
    stmt = select(Branch).where(Branch.activo)
    if data.sucursal_id:
        stmt = stmt.where(Branch.id == data.sucursal_id)
    candidates = []
    if addr is None:
        branch = db.scalar(stmt)
        result = offer(db, branch, data, None) if branch else None
        if result:
            candidates.append(result)
    else:
        from app.modules.users.model import User
        from app.core.roles import RoleID
        from app.core.auth import authentication_error, validate_active_role

        actor_id, version = actor.id, actor.session_version
        needed = {i.producto_id: i.cantidad for i in data.productos}
        rows = db.execute(
            stmt.add_columns(policy.c.datos, Product.id, Inventory.cantidad)
            .join(policy, policy.c.sucursal_id == Branch.id)
            .join(Inventory, Inventory.sucursal_id == Branch.id)
            .join(Product, Product.id == Inventory.producto_id)
            .where(Product.id.in_(needed), Product.activo, Inventory.asignado)
            .order_by(Branch.id)
        )
        eligible = {}
        for branch, cfg, pid, qty in rows:
            if (
                cfg.get("habilitada")
                and branch.latitud is not None
                and branch.longitud is not None
                and qty >= needed[pid]
                and (data.metodo != "CONTRA_ENTREGA" or cfg.get("contra_entrega"))
            ):
                origin, available = eligible.setdefault(
                    branch.id, ([str(branch.latitud), str(branch.longitud)], set())
                )
                available.add(pid)
        db.rollback()
        deadline = monotonic() + 2 * settings.routing_timeout_seconds
        distances = {}
        for bid, (origin, available) in eligible.items():
            if available != needed.keys():
                continue
            timeout = min(settings.routing_timeout_seconds, deadline - monotonic())
            if timeout <= 0:
                raise HTTPException(503, "Tiempo de cotización agotado")
            km = provider.kilometres(
                origin, [addr["latitud"], addr["longitud"]], timeout
            )
            if km is not None:
                distances[bid] = dict(
                    origen=origin, domicilio=addr, distancia_km=str(km)
                )
        if not db.scalar(
            select(User.id)
            .where(
                User.id == actor_id,
                User.activo,
                User.rol_id == RoleID.CLIENTE,
                User.session_version == version,
            )
            .with_for_update(read=True)
        ):
            raise authentication_error()
        validate_active_role(db, RoleID.CLIENTE)
        if (
            own_customer(db, actor).id != cid
            or owned(db, cid, data.domicilio_id)["datos"] != addr
        ):
            raise HTTPException(409, "Cambió la dirección de entrega")
        method_available(db, data.metodo, actor_id=actor_id)
        for branch in db.scalars(
            stmt.where(Branch.id.in_(distances)).order_by(Branch.id)
        ):
            result = offer(
                db, branch, data, addr, previous=distances[branch.id], lock_stock=False
            )
            if result:
                candidates.append(result)
    if not candidates:
        raise HTTPException(409, "Ninguna sucursal elegible para el carrito")
    result = min(
        candidates, key=lambda x: (Decimal(x["distancia_km"] or 0), x["sucursal_id"])
    )
    expires = utcnow() + timedelta(minutes=settings.quote_minutes)
    qid = db.scalar(
        insert(quote)
        .values(
            cliente_id=cid,
            solicitud=data.model_dump(mode="json"),
            oferta=result,
            vence=expires,
        )
        .returning(quote.c.id)
    )
    return {"cotizacion_id": qid, "vence": expires, **result}


def commercial_terms(offer):
    if offer is None:
        return None
    return {
        **offer,
        "productos": [
            {k: v for k, v in item.items() if k != "existencias"}
            for item in offer["productos"]
        ],
    }


@atomic
def checkout(db, actor, data, key):
    cid = customer_lock(db, actor)
    prior, digest = begin_idempotency(
        db, actor, "checkout_movil", key, data.model_dump()
    )
    if prior:
        return {"pedido_id": prior}
    q = db.execute(
        select(quote)
        .where(quote.c.id == data.cotizacion_id, quote.c.cliente_id == cid)
        .with_for_update()
    ).first()
    if not q:
        raise HTTPException(404, "Cotización no encontrada")
    if expired(q.vence) or db.scalar(
        select(dispatch.c.pedido_id).where(dispatch.c.cotizacion_id == q.id)
    ):
        raise HTTPException(409, "Cotización vencida o utilizada")
    request = QuoteRequest.model_validate(q.solicitud)
    method_available(db, request.metodo, actor_id=actor.id)
    branch = db.scalar(
        select(Branch)
        .where(Branch.id == q.oferta["sucursal_id"], Branch.activo)
        .with_for_update(read=True)
    )
    addr = (
        owned(db, cid, request.domicilio_id)["datos"] if request.domicilio_id else None
    )
    if not branch or commercial_terms(
        offer(db, branch, request, addr, previous=q.oferta)
    ) != commercial_terms(q.oferta):
        raise HTTPException(
            409, "Cambió la oferta. Solicita y confirma otra cotización"
        )
    result = order_service.create(
        db,
        OrderCreate(cliente_id=cid, sucursal_id=branch.id, productos=request.productos),
        usuario_id=actor.id,
        commit=False,
    )
    order = db.get(Order, result.id)
    order.total = money(order.subtotal + Decimal(q.oferta["envio"]))
    if order.total != Decimal(q.oferta["total"]):
        raise HTTPException(409, "El precio cambió")
    sale = sale_for_order(db, actor, order)
    sale.vence_at = utcnow() + timedelta(minutes=settings.reserva_minutos)
    db.execute(
        insert(dispatch).values(pedido_id=order.id, cotizacion_id=q.id, fase="RECIBIDO")
    )
    from .operations import event

    event(db, actor, order.id, None, "RECIBIDO")
    record(db, "PEDIDO", order, actor)
    finish_idempotency(db, actor, "checkout_movil", key, digest, order.id)
    return {"pedido_id": order.id}
