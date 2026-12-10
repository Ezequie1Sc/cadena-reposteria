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
from app.modules.payments.model import Payment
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


def cancel_locked(db, actor, sale, data, *, expiring=False):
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
            .with_for_update()
        )
    )
    for p in payments:
        if expiring and mobile and p.proveedor == "MERCADO_PAGO":
            if p.estado in {"PENDIENTE", "EN_PROCESO"}:
                ordinary = (mobile["fase"] == "RECIBIDO" and invoice is None
                            and not any(other.estado in {"APROBADO","REEMBOLSADO"} for other in payments))
                reason = ("Reserva vencida; conciliar con Mercado Pago" if ordinary
                          else "Reserva vencida; revisión comercial y financiera")
                record(db, "PAGO", p, actor, p.estado, reason)
                if ordinary:
                    from app.shared.commerce_models import CommercialEvent
                    db.add(CommercialEvent(recurso="RESERVA_MP", recurso_id=p.id, anterior="ACTIVA",
                                           estado="LIBERADA", origen="SISTEMA", motivo=reason))
                continue
            if p.estado == "APROBADO":
                from app.modules.payments.checkout import needs_review
                if needs_review(db, sale.id):
                    continue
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


@atomic
def expire_sales(db, actor, limit=100):
    from app.shared.commerce import CancelRequest
    ids = list(
        db.scalars(
            select(Sale.id)
            .where(Sale.estado == "PENDIENTE", Sale.vence_at <= utcnow())
            .order_by(Sale.id)
            .limit(limit)
        )
    )
    cancelled = []
    for sid in ids:
        from app.modules.sales.repository import load_sale
        from app.modules.payments.checkout import reconcile_attempt
        from app.modules.mobile.model import mp_attempt

        if actor:
            get_sale(db, actor, sid)
        pending = list(db.scalars(select(Payment.id).join(mp_attempt, mp_attempt.c.pago_id == Payment.id)
                       .where(Payment.venta_id == sid, Payment.estado.in_(["PENDIENTE", "EN_PROCESO"]))))
        db.commit()
        for pid in pending:
            try:
                reconcile_attempt(db, pid, close_expired=True)
            except HTTPException as exc:
                db.rollback()
                if exc.status_code != 503:
                    raise

        sale = (
            load_sale(db, sid, lock=True)
            if actor is None
            else get_sale(db, actor, sid, lock=True)
        )
        if sale.estado == "PENDIENTE" and expired(sale.vence_at):
            from app.modules.payments.checkout import needs_review
            confirmed = db.scalar(select(Payment.id).where(Payment.venta_id == sid,
                                  Payment.proveedor == "MERCADO_PAGO", Payment.estado == "APROBADO").limit(1))
            if confirmed and not needs_review(db, sid):
                db.commit()
                continue
            cancel_locked(
                db, actor, sale, CancelRequest(motivo="Vencimiento de reserva sin pago"), expiring=True
            )
            cancelled.append(sid)
        db.commit()
    return {"ventas_canceladas": cancelled}
