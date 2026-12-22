import logging
from datetime import timedelta
from uuid import uuid4
from fastapi import HTTPException
from sqlalchemy import select
from app.core.permissions import scope_branch, RoleID
from app.modules.branches.model import Branch
from app.modules.customers.model import Customer
from app.modules.employees.model import Employee
from app.modules.users.model import User
from app.modules.products.model import Product
from app.modules.orders.model import Order
from app.modules.sales.model import Sale, SaleDetail
from app.modules.sales.repository import get_sale
from app.modules.payments.model import Payment, PaymentMethod
from app.modules.invoices.model import Invoice
from app.modules.inventory.commercial import price_lines, move_stock
from app.shared.commerce import (
    atomic,
    money,
    utcnow,
    expired,
    record,
    begin_idempotency,
    finish_idempotency,
)


def response(sale):
    from app.modules.sales.schemas import SaleResponse

    return SaleResponse.model_validate(sale)


@atomic
def create_sale(db, actor, data, key):
    scope_branch(db, actor, data.sucursal_id)
    prior, digest = begin_idempotency(
        db, actor, "venta", key, data.model_dump(mode="json")
    )
    if prior:
        return response(get_sale(db, actor, prior))
    sale = reserve_sale(db, actor, data)
    finish_idempotency(db, actor, "venta", key, digest, sale.id)
    return response(sale)


def reserve_sale(db, actor, data):
    branch = db.scalar(
        select(Branch).where(Branch.id == data.sucursal_id).with_for_update(read=True)
    )
    if branch is None:
        raise HTTPException(404, "Sucursal no encontrada")
    if not branch.activo:
        raise HTTPException(409, "Sucursal inactiva")
    stmt = (
        select(Employee)
        .join(User, User.id == Employee.usuario_id)
        .where(
            Employee.sucursal_id == data.sucursal_id,
            Employee.activo.is_(True),
            User.activo.is_(True),
            User.rol_id == RoleID.EMPLEADO,
        )
    )
    if actor.rol_id == RoleID.EMPLEADO:
        stmt = stmt.where(Employee.usuario_id == actor.id)
    elif data.empleado_id is not None:
        stmt = stmt.where(Employee.id == data.empleado_id)
    else:
        raise HTTPException(422, "El administrador debe indicar empleado_id")
    employee = db.scalar(stmt.with_for_update(read=True, of=Employee))
    if employee is None:
        raise HTTPException(403, "Empleado activo de la sucursal requerido")
    if data.empleado_id is not None and data.empleado_id != employee.id:
        raise HTTPException(403, "No puedes atribuir la venta a otro empleado")
    if data.cliente_id is not None:
        customer = db.scalar(
            select(Customer)
            .where(Customer.id == data.cliente_id)
            .with_for_update(read=True)
        )
        if customer is None:
            raise HTTPException(404, "Cliente no encontrado")
        if not customer.activo:
            raise HTTPException(409, "Cliente inactivo")
    lines = price_lines(db, sorted(data.productos, key=lambda x: x.producto_id))
    total = money(sum(x["subtotal"] for x in lines))
    if total <= 0:
        raise HTTPException(409, "La venta debe tener importe positivo")
    sale = Sale(
        numero_venta="VEN-" + uuid4().hex,
        cliente_id=data.cliente_id,
        empleado_id=employee.id,
        sucursal_id=data.sucursal_id,
        tipo="FISICA",
        subtotal=total,
        total=total,
        descuento=0,
        vence_at=utcnow() + timedelta(minutes=30),
    )
    db.add(sale)
    db.flush()
    sale.detalles = [SaleDetail(**line) for line in lines]
    db.flush()
    move_stock(
        db,
        sale.sucursal_id,
        sale.detalles,
        restore=False,
        resource="VENTA",
        resource_id=sale.id,
        actor_id=actor.id,
    )
    record(db, "VENTA", sale, actor)
    return sale


def sale_for_order(db, actor, order):
    sale = db.scalar(select(Sale).where(Sale.pedido_id == order.id).with_for_update())
    if sale is not None:
        return sale
    if order.estado in {"CANCELADO", "ENTREGADO"}:
        raise HTTPException(
            409, "Pedido histórico finalizado; requiere conciliación administrativa"
        )
    sale = Sale(
        numero_venta="VEN-" + uuid4().hex,
        cliente_id=order.cliente_id,
        sucursal_id=order.sucursal_id,
        pedido_id=order.id,
        tipo="EN_LINEA",
        subtotal=order.subtotal,
        descuento=order.descuento,
        total=order.total,
        vence_at=utcnow() + timedelta(hours=24),
    )
    db.add(sale)
    db.flush()
    for d in order.detalles:
        product = db.get(Product, d.producto_id)
        db.add(
            SaleDetail(
                venta_id=sale.id,
                producto_id=d.producto_id,
                cantidad=d.cantidad,
                precio_unitario=d.precio_unitario,
                descuento=d.descuento,
                subtotal=d.subtotal,
                producto_nombre=product.nombre if product else None,
                producto_sku=product.sku if product else None,
            )
        )
    db.flush()
    db.refresh(sale, attribute_names=["detalles"])
    record(
        db,
        "VENTA",
        sale,
        actor,
        reason="Vinculada al pedido; reserva existente, sin doble descuento",
    )
    return sale


def cancel_locked(db, actor, sale, data, *, expiration_evidence=None):
    if sale.estado == "CONFIRMADA" and sale.tipo == "FISICA":
        raise HTTPException(409, "Una venta presencial cobrada requiere una devolución")
    from app.modules.mobile.operations import info, event
    from app.modules.mobile.model import dispatch
    from sqlalchemy import update

    mobile = info(db, sale.pedido_id) if sale.pedido_id else None
    if mobile and actor and actor.rol_id == RoleID.EMPLEADO:
        from app.modules.mobile.operations import permit

        permit(db, actor, "gestionar_pedidos")
    if mobile and mobile["fase"] in {"EN_CAMINO", "ENTREGADO"}:
        raise HTTPException(409, "Registra primero la incidencia de entrega")
    if sale.vence_at is None and not mobile:
        raise HTTPException(
            409, "Venta histórica sin reserva verificable; requiere conciliación"
        )
    if sale.estado == "CANCELADA":
        raise HTTPException(409, "La venta ya está cancelada")
    order = db.get(Order, sale.pedido_id) if sale.pedido_id else None
    if order and order.estado == "ENTREGADO":
        raise HTTPException(409, "Pedido entregado; devolución fuera de este flujo")
    if (
        actor
        and actor.rol_id == RoleID.CLIENTE
        and (sale.estado != "PENDIENTE" or (order and order.estado != "PENDIENTE"))
    ):
        raise HTTPException(
            403, "El cliente sólo puede cancelar pedidos pendientes sin pago confirmado"
        )
    invoice = db.scalar(select(Invoice).where(Invoice.venta_id == sale.id))
    if invoice and invoice.estado == "EMITIDA":
        raise HTTPException(409, "Registra primero la cancelación fiscal externa")
    payments = list(
        db.scalars(
            select(Payment)
            .where(Payment.venta_id == sale.id)
            .order_by(Payment.id)
            .execution_options(populate_existing=expiration_evidence is not None)
            .with_for_update()
        )
    )
    # La cancelación manual no aporta una consulta terminal de Orders.
    if expiration_evidence is None and sale.estado == "PENDIENTE" and not _unpaid(db, sale.id, payments, {}):
        raise HTTPException(409, "Conciliar los pagos pendientes antes de cancelar")
    if expiration_evidence is not None:
        if (sale.estado != "PENDIENTE" or not expired(sale.vence_at)
                or (order and order.estado != "PENDIENTE")
                or (mobile and mobile["fase"] != "RECIBIDO")
                or not _unpaid(db, sale.id, payments, expiration_evidence)):
            return None
    for p in payments:
        if p.proveedor == "MERCADO_PAGO" and p.estado == "EN_PROCESO" and p.paid_at:
            raise HTTPException(409, "Revisa el incidente financiero antes de cancelar")
        if p.estado == "APROBADO":
            if p.proveedor == "MERCADO_PAGO":
                raise HTTPException(409, "Se requiere un reembolso verificado por Mercado Pago")
            if not actor or actor.rol_id != RoleID.ADMINISTRADOR:
                raise HTTPException(
                    403, "Sólo administrador puede registrar devolución"
                )
            if not data.reembolso_referencia:
                raise HTTPException(
                    409, "Se requiere referencia de devolución manual completa"
                )
            p.estado = "REEMBOLSADO"
            record(db, "PAGO", p, actor, "APROBADO", data.reembolso_referencia)
        elif p.estado in {"PENDIENTE", "EN_PROCESO"}:
            old = p.estado
            p.estado = "CANCELADO"
            record(db, "PAGO", p, actor, old, data.motivo)
    if (not mobile or mobile["fase"] in {"RECIBIDO", "CONFIRMADO"}) and not any(
        p.estado == "REEMBOLSADO" for p in payments
    ):
        move_stock(
            db,
            sale.sucursal_id,
            sale.detalles,
            restore=True,
            resource="PEDIDO" if order else "VENTA",
            resource_id=order.id if order else sale.id,
            actor_id=actor.id if actor else None,
        )
    if order:
        old = order.estado
        order.estado = "CANCELADO"
        record(db, "PEDIDO", order, actor, old, data.motivo)
    if invoice and invoice.estado == "PENDIENTE":
        invoice.estado = "CANCELADA"
        record(db, "FACTURA", invoice, actor, "PENDIENTE", data.motivo)
    if mobile:
        db.execute(
            update(dispatch)
            .where(dispatch.c.pedido_id == sale.pedido_id)
            .values(fase="CANCELADO")
        )
        event(db, actor, sale.pedido_id, mobile["fase"], "CANCELADO", data.motivo)
    old = sale.estado
    sale.estado = "CANCELADA"
    record(db, "VENTA", sale, actor, old, data.motivo)
    return response(sale)


@atomic
def cancel_sale(db, actor, sale_id, data):
    return cancel_locked(db, actor, get_sale(db, actor, sale_id, lock=True), data)


def _unpaid(db, sid, payments, evidence):
    """Con pedido, venta y pagos bloqueados, verificar cada intento contra el diario."""
    from app.modules.mobile.model import mp_attempt, mp_event
    from app.modules.payments.checkout import needs_review

    if needs_review(db, sid):
        return False
    for pay in payments:
        if pay.paid_at:
            return False
        # Una solicitud interna de efectivo sin referencia no inicia un cargo externo.
        if (pay.proveedor == "INTERNO" and pay.estado == "PENDIENTE"
                and not pay.referencia and not pay.proveedor_payment_id
                and db.scalar(select(PaymentMethod.codigo).where(
                    PaymentMethod.id == pay.metodo_pago_id)) == "EFECTIVO"):
            continue
        if pay.estado not in {"RECHAZADO", "CANCELADO", "VENCIDO"}:
            return False
        if pay.proveedor == "INTERNO":
            continue
        if pay.proveedor != "MERCADO_PAGO" or pay.id not in evidence:
            return False
        snapshot = evidence[pay.id]
        resource, version, state = snapshot.id, snapshot.last_updated_date, snapshot.payment_state()
        transactions = snapshot.transactions.payments
        if (not snapshot.closed_without_charge() or snapshot.external_reference != pay.referencia
                or snapshot.total_amount != pay.monto or snapshot.currency != pay.moneda
                or (transactions[0].id if transactions else None) != pay.proveedor_payment_id):
            return False
        if db.scalar(select(mp_event.c.pago_externo).where(
            mp_event.c.pago_id == pay.id, mp_event.c.version > version
        ).limit(1)):
            return False
        if state != pay.estado or not db.scalar(
            select(mp_attempt.c.pago_id)
            .join(mp_event, mp_event.c.pago_id == mp_attempt.c.pago_id)
            .where(mp_attempt.c.pago_id == pay.id, mp_attempt.c.estado == state,
                   mp_attempt.c.orden_externa == resource, mp_attempt.c.actualizado == version,
                   mp_attempt.c.referencia == snapshot.external_reference,
                   mp_event.c.pago_externo == resource, mp_event.c.version == version,
                   mp_event.c.estado == state, mp_event.c.resultado == "APLICADO",
                   mp_event.c.monto == pay.monto, mp_event.c.moneda == pay.moneda,
                   mp_event.c.reembolsado == 0)
        ):
            return False
    return True


def _expire_one(db, actor, sid):
    from app.shared.commerce import CancelRequest
    from app.modules.sales.repository import load_sale
    from app.modules.payments.checkout import reconcile_attempt, needs_review
    from app.modules.mobile.model import mp_attempt

    if needs_review(db, sid):
        return False
    attempts = list(db.scalars(
        select(Payment.id).join(mp_attempt, mp_attempt.c.pago_id == Payment.id)
        .where(Payment.venta_id == sid, Payment.proveedor == "MERCADO_PAGO",
               Payment.estado.not_in(["APROBADO", "REEMBOLSADO"]))
        .order_by(Payment.id)
    ))
    db.commit()
    # Nunca mantener bloqueos comerciales durante la consulta al proveedor.
    evidence = {}
    for pid in attempts:
        result = reconcile_attempt(db, pid, close_expired=True)
        if result:
            evidence[pid] = result

    sale = load_sale(db, sid, lock=True) if actor is None else get_sale(db, actor, sid, lock=True)
    if sale.estado != "PENDIENTE" or not expired(sale.vence_at):
        return False
    return cancel_locked(
        db, actor, sale, CancelRequest(motivo="Vencimiento de reserva sin pago"),
        expiration_evidence=evidence,
    ) is not None


@atomic
def expire_sales(db, actor, limit=100, *, after_id=0, through_id=None):
    query = select(Sale.id).where(
        Sale.estado == "PENDIENTE", Sale.vence_at <= utcnow(), Sale.id > after_id
    )
    if through_id is not None:
        query = query.where(Sale.id <= through_id)
    ids = list(db.scalars(query.order_by(Sale.id).limit(limit)))
    cancelled, deferred, errors = [], [], 0
    for sid in ids:
        if actor:
            get_sale(db, actor, sid)
        try:
            changed = _expire_one(db, actor, sid)
            db.commit()
            if changed:
                cancelled.append(sid)
            elif db.scalar(select(Sale.estado).where(Sale.id == sid)) == "PENDIENTE":
                deferred.append(sid)
        except HTTPException as exc:
            db.rollback()
            if exc.status_code not in {404, 409, 503}:
                raise
            deferred.append(sid)
            errors += 1
            logging.getLogger(__name__).warning(
                "event=expiration_deferred sale_id=%s status=%s", sid, exc.status_code
            )
    result = {"ventas_canceladas": cancelled}
    if through_id is not None:
        result.update(revisadas=len(ids), diferidas=deferred, errores=errors,
                      ultimo_id=ids[-1] if ids else None)
    return result
