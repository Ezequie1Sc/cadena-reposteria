from decimal import Decimal

from fastapi import HTTPException
from sqlalchemy import case, func, insert, select, update

from app.core.permissions import RoleID, employee_branch_id
from app.modules.branches.model import Branch
from app.modules.customers.model import Customer
from app.modules.employees.model import Employee
from app.modules.inventory.model import Inventory
from app.modules.payments.model import Payment, PaymentMethod
from app.modules.products.model import Product
from app.modules.sales.model import Sale
from app.modules.sales.schemas import SaleCreate
from app.modules.sales.service import reserve_sale
from app.modules.tickets.model import Ticket
from app.modules.tickets.service import present
from app.shared.commerce import (
    atomic,
    begin_idempotency,
    finish_idempotency,
    money,
    record,
    utcnow,
)

from .model import access, cart, ledger, receipt, refund, refund_line, register, shift
from .schemas import Basket


def operator(db, actor, permission="operar_caja"):
    branch = employee_branch_id(db, actor)
    if not branch:
        raise HTTPException(403, "Se requiere un empleado responsable de caja")
    grants = db.execute(select(access).where(access.c.usuario_id == actor.id)).first()
    if (
        not grants
        or grants.baja
        or grants.suspendido
        or not grants._mapping[permission]
    ):
        raise HTTPException(403, "Permiso de caja insuficiente")
    return db.scalar(select(Employee).where(Employee.usuario_id == actor.id)), branch


def session_row(
    db,
    sid,
    actor,
    permission="operar_caja",
    admin=False,
    context=None,
    allow_closed=False,
):
    stmt = (
        select(shift, register.c.sucursal_id)
        .join(register, shift.c.caja_id == register.c.id)
        .where(shift.c.id == sid)
    )
    if not (admin and actor.rol_id == RoleID.ADMINISTRADOR):
        employee, branch = context or operator(db, actor, permission)
        stmt = stmt.where(
            shift.c.empleado_id == employee.id, register.c.sucursal_id == branch
        )
    row = db.execute(stmt.with_for_update(of=shift)).mappings().first()
    if not row:
        raise HTTPException(404, "Sesión de caja no encontrada")
    if row["cierre"] and not allow_closed:
        raise HTTPException(409, "Caja cerrada")
    return row


def expected(db, row):
    signed = case(
        (ledger.c.tipo.in_(["RETIRO", "DEVOLUCION"]), -ledger.c.importe),
        else_=ledger.c.importe,
    )
    delta = db.scalar(select(func.sum(signed)).where(ledger.c.sesion_id == row["id"]))
    return row["fondo"] + (delta or Decimal("0.00"))


def add(db, table, **values):
    return dict(
        db.execute(insert(table).values(**values).returning(*table.c)).mappings().one()
    )


@atomic
def open_shift(db, actor, data):
    employee, branch = operator(db, actor)
    box = db.execute(
        select(register)
        .where(register.c.id == data.caja_id, register.c.sucursal_id == branch)
        .with_for_update()
    ).first()
    if not box:
        raise HTTPException(404, "Caja no encontrada en tu sucursal")
    return add(db, shift, caja_id=box.id, empleado_id=employee.id, fondo=data.fondo)


@atomic
def register_box(db, data):
    if not db.scalar(select(Branch.activo).where(Branch.id == data.sucursal_id)):
        raise HTTPException(409, "Sucursal inactiva o inexistente")
    return add(db, register, **data.model_dump())


@atomic
def close_shift(db, actor, sid, data):
    row = session_row(db, sid, actor, admin=True)
    value = expected(db, row)
    db.execute(
        update(shift)
        .where(shift.c.id == sid)
        .values(cierre=utcnow(), contado=data.contado, esperado_cierre=value)
    )
    db.execute(
        update(cart)
        .where(cart.c.sesion_id == sid, cart.c.estado == "EN_ESPERA")
        .values(estado="EXPIRADO")
    )
    from app.modules.auth.audit import record_event

    record_event(db, actor.id, actor.id, f"CIERRE_CAJA_{sid}")
    return {
        "sesion_id": sid,
        "esperado": value,
        "contado": data.contado,
        "diferencia": data.contado - value,
    }


@atomic
def movement(db, actor, sid, data, key):
    if data.tipo == "RETIRO" and actor.rol_id != RoleID.ADMINISTRADOR:
        raise HTTPException(403, "Retiro reservado al administrador")
    prior, digest = begin_idempotency(
        db, actor, "mov_caja", key, {"sesion_id": sid, **data.model_dump()}
    )
    row = session_row(db, sid, actor, admin=True, allow_closed=bool(prior))
    if prior:
        return dict(
            db.execute(select(ledger).where(ledger.c.id == prior)).mappings().one()
        )
    if data.tipo == "RETIRO" and data.importe > expected(db, row):
        raise HTTPException(409, "Efectivo insuficiente")
    item = add(db, ledger, sesion_id=sid, usuario_id=actor.id, **data.model_dump())
    finish_idempotency(db, actor, "mov_caja", key, digest, item["id"])
    return item


def held(db, sid, cid):
    row = db.execute(
        select(cart).where(cart.c.id == cid, cart.c.sesion_id == sid).with_for_update()
    ).first()
    if not row or row.estado != "EN_ESPERA":
        raise HTTPException(409, "Carrito no disponible")
    return row


@atomic
def hold(db, actor, sid, data, key=None, previous=None):
    row = session_row(db, sid, actor, "vender")
    content = data.model_dump(mode="json")
    if key:
        prior, digest = begin_idempotency(db, actor, "pos_pausa", key, {
            "sesion": sid, "anterior": previous, "contenido": content,
        })
        if prior:
            return db.execute(select(cart).where(
                cart.c.id == prior, cart.c.sesion_id == sid
            )).mappings().one()
    if previous is not None:
        held(db, sid, previous)
    if data.cliente_id and not db.scalar(
        select(Customer.activo).where(Customer.id == data.cliente_id)
    ):
        raise HTTPException(409, "Cliente no disponible")
    stock = dict(
        db.execute(
            select(Inventory.producto_id, Inventory.cantidad)
            .join(Product)
            .where(
                Inventory.sucursal_id == row["sucursal_id"],
                Inventory.producto_id.in_([i.producto_id for i in data.productos]),
                Inventory.asignado,
                Product.activo,
            )
        ).all()
    )
    if any(stock.get(i.producto_id, 0) < i.cantidad for i in data.productos):
        raise HTTPException(409, "Producto no disponible")
    # Cada nueva pausa reemplaza la anterior sin reutilizar su identificador.
    # Otra pestaña con una copia antigua no podrá cobrar el contenido equivocado.
    if previous is not None:
        db.execute(update(cart).where(cart.c.id == previous).values(estado="DESCARTADO"))
    result = add(db, cart, sesion_id=sid, contenido=content)
    if key:
        finish_idempotency(db, actor, "pos_pausa", key, digest, result["id"])
    return result


@atomic
def discard(db, actor, sid, cid):
    session_row(db, sid, actor, "vender")
    held(db, sid, cid)
    db.execute(update(cart).where(cart.c.id == cid).values(estado="DESCARTADO"))
    return {"estado": "DESCARTADO"}


@atomic
def checkout(db, actor, data, key):
    employee, branch = operator(db, actor, "vender")
    # Conservar la huella de cobros anteriores a V4.0.
    payload = data.model_dump(mode="json")
    for field in ("edicion", "total_esperado"):
        if payload[field] is None:
            del payload[field]
    prior, digest = begin_idempotency(db, actor, "pos_checkout", key, payload)
    if prior:
        sale = db.get(Sale, prior)
        if sale.sucursal_id != branch:
            raise HTTPException(403, "Venta de otra sucursal")
        return present(
            db, db.scalar(select(Ticket).where(Ticket.venta_id == prior)), sale
        )
    session_row(db, data.sesion_id, actor, "vender", context=(employee, branch))
    basket = data.compra
    if data.carrito_id:
        original = held(db, data.sesion_id, data.carrito_id)
        basket = data.edicion or Basket.model_validate(original.contenido)
    method = db.scalar(
        select(PaymentMethod)
        .where(PaymentMethod.codigo == data.metodo, PaymentMethod.activo)
        .with_for_update(read=True)
    )
    if not method:
        raise HTTPException(409, "Método de pago no disponible")
    sale = reserve_sale(
        db, actor, SaleCreate(sucursal_id=branch, **basket.model_dump())
    )
    if data.total_esperado is not None and data.total_esperado != sale.total:
        raise HTTPException(409, "Cambió el importe. Recupera la venta y revisa el total.")
    sale.numero_venta = f"VEN-{sale.id:05d}"
    sale.vence_at = None
    sale.estado = "CONFIRMADA"
    change = None
    if data.metodo == "EFECTIVO":
        if data.efectivo_recibido < sale.total:
            raise HTTPException(409, "Efectivo insuficiente")
        change = money(data.efectivo_recibido - sale.total)
        add(
            db,
            ledger,
            sesion_id=data.sesion_id,
            usuario_id=actor.id,
            tipo="VENTA",
            importe=sale.total,
            venta_id=sale.id,
        )
    payment = Payment(
        venta_id=sale.id,
        metodo_pago_id=method.id,
        monto=sale.total,
        referencia=data.referencia,
        estado="APROBADO",
        paid_at=utcnow(),
        confirmado_por=actor.id,
    )
    ticket = Ticket(venta_id=sale.id, numero_ticket=f"TIC-{sale.id:05d}")
    db.add_all([payment, ticket])
    db.flush()
    record(db, "PAGO", payment, actor)
    record(db, "VENTA", sale, actor, "PENDIENTE", "Checkout POS")
    save_snapshot(
        db,
        actor,
        sale,
        data.sesion_id,
        data.metodo,
        data.efectivo_recibido,
        change,
        data.referencia,
    )
    if data.carrito_id:
        db.execute(
            update(cart).where(cart.c.id == data.carrito_id).values(
                estado="COBRADO", contenido=basket.model_dump(mode="json")
            )
        )
    finish_idempotency(db, actor, "pos_checkout", key, digest, sale.id)
    return present(db, ticket, sale)


@atomic
def return_items(db, actor, sale_id, data, key):
    prior, digest = begin_idempotency(
        db,
        actor,
        "pos_devolucion",
        key,
        {"venta_id": sale_id, **data.model_dump(mode="json")},
    )
    if prior:
        return dict(
            db.execute(select(refund).where(refund.c.id == prior)).mappings().one()
        )
    row = session_row(db, data.sesion_id, actor, admin=True)
    sale = db.scalar(
        select(Sale)
        .where(Sale.id == sale_id, Sale.sucursal_id == row["sucursal_id"])
        .with_for_update()
    )
    info = db.execute(select(receipt).where(receipt.c.venta_id == sale_id)).first()
    if not sale or not info or sale.estado != "CONFIRMADA":
        raise HTTPException(409, "Venta POS no disponible para devolución")
    if info.metodo != "EFECTIVO" and not data.referencia:
        raise HTTPException(
            422, "Registra la referencia del reembolso externo verificado"
        )
    lines = {line.producto_id: line for line in sale.detalles}
    total = Decimal("0.00")
    refunded = dict(
        db.execute(
            select(refund_line.c.producto_id, func.sum(refund_line.c.cantidad))
            .join(refund)
            .where(refund.c.venta_id == sale_id)
            .group_by(refund_line.c.producto_id)
        ).all()
    )
    for item in data.productos:
        previous = refunded.get(item.producto_id, 0)
        line = lines.get(item.producto_id)
        if not line or item.cantidad + previous > line.cantidad:
            raise HTTPException(409, "Cantidad superior al saldo devolvible")
        total += money(
            line.subtotal * (previous + item.cantidad) / line.cantidad
        ) - money(line.subtotal * previous / line.cantidad)
    if info.metodo == "EFECTIVO" and total > expected(db, row):
        raise HTTPException(409, "Efectivo insuficiente en caja")
    result = add(
        db,
        refund,
        venta_id=sale_id,
        sesion_id=data.sesion_id,
        usuario_id=actor.id,
        motivo=data.motivo,
        importe=total,
        referencia=data.referencia,
    )
    db.execute(
        insert(refund_line),
        [
            dict(devolucion_id=result["id"], **item.model_dump())
            for item in data.productos
        ],
    )
    if info.metodo == "EFECTIVO":
        add(
            db,
            ledger,
            sesion_id=data.sesion_id,
            usuario_id=actor.id,
            venta_id=sale_id,
            tipo="DEVOLUCION",
            importe=total,
            motivo=data.motivo,
        )
    record(db, "VENTA", sale, actor, "CONFIRMADA", f"Devolución {result['id']}")
    finish_idempotency(db, actor, "pos_devolucion", key, digest, result["id"])
    return result


def save_snapshot(db, actor, sale, sid, method, received, change, reference):
    from sqlalchemy import text

    commercial_name = None
    from app.core.config import settings

    if (
        settings.administracion_habilitada
        and db.get_bind().dialect.name == "postgresql"
    ):
        commercial_name = db.scalar(
            text("SELECT datos->>'nombre' FROM gestion_interna.identidad WHERE id=1")
        )
    add(
        db,
        receipt,
        venta_id=sale.id,
        sesion_id=sid,
        recibido=received,
        cambio=change,
        comercio=commercial_name or "DulceGestión",
        empleado=f"{actor.nombre} {actor.apellido}",
        sucursal=db.get(Branch, sale.sucursal_id).nombre,
        metodo=method,
        referencia=reference,
    )


def settle_reserved(db, actor, sale, payment):
    """Concilia una reserva presencial v2 manteniendo su único descuento de inventario."""
    employee, branch = operator(db, actor, "vender")
    sid = db.scalar(
        select(shift.c.id)
        .join(register)
        .where(
            shift.c.empleado_id == employee.id,
            shift.c.cierre.is_(None),
            register.c.sucursal_id == branch,
        )
    )
    if not sid or branch != sale.sucursal_id:
        raise HTTPException(
            409, "Abre una sesión de caja de la sucursal para conciliar"
        )
    session_row(db, sid, actor, "vender")
    method = db.get(PaymentMethod, payment.metodo_pago_id)
    if not method.activo or (method.codigo != "EFECTIVO" and not payment.referencia):
        raise HTTPException(409, "Método o referencia no disponible")
    cash = method.codigo == "EFECTIVO"
    if cash:
        add(
            db,
            ledger,
            sesion_id=sid,
            usuario_id=actor.id,
            tipo="VENTA",
            importe=sale.total,
            venta_id=sale.id,
        )
    save_snapshot(
        db,
        actor,
        sale,
        sid,
        method.codigo,
        sale.total if cash else None,
        money(0) if cash else None,
        payment.referencia,
    )
    if not db.scalar(select(Ticket.id).where(Ticket.venta_id == sale.id)):
        db.add(Ticket(venta_id=sale.id, numero_ticket=f"TIC-{sale.id:05d}"))
    sale.vence_at = None
