from fastapi import HTTPException
from sqlalchemy import select
from app.core.roles import RoleID
from app.modules.invoices.model import Invoice
from app.modules.orders.model import Order
from app.modules.payments.model import Payment
from app.modules.sales.repository import get_sale


def get_invoice(db, actor, invoice_id, lock=False):
    sale_id = db.scalar(select(Invoice.venta_id).where(Invoice.id == invoice_id))
    if sale_id is None:
        raise HTTPException(404, "Solicitud no encontrada")
    sale = get_sale(db, actor, sale_id, lock=lock)
    stmt = select(Invoice).where(Invoice.id == invoice_id)
    if lock:
        stmt = stmt.with_for_update().execution_options(populate_existing=True)
    invoice = db.scalar(stmt)
    if actor.rol_id == RoleID.CLIENTE and invoice.cliente_id != sale.cliente_id:
        raise HTTPException(404, "Solicitud no encontrada")
    return invoice, sale


def eligible(db, sale, *, lock=False):
    if sale.estado != "CONFIRMADA" or sale.total <= 0:
        return False
    if sale.pedido_id is not None:
        order = db.get(Order, sale.pedido_id)
        if (not order or order.estado == "CANCELADO" or order.cliente_id != sale.cliente_id
                or order.sucursal_id != sale.sucursal_id or order.total != sale.total):
            return False
    payment = select(Payment.id).where(
        Payment.venta_id == sale.id, Payment.estado == "APROBADO",
        Payment.monto == sale.total, Payment.moneda == "MXN",
    )
    return db.scalar(payment.with_for_update(read=True) if lock else payment) is not None


def order_billing(db, sale, order):
    if sale.cliente_id != order.cliente_id:
        return None
    invoice = db.scalar(select(Invoice).where(Invoice.venta_id == sale.id))
    if invoice and invoice.cliente_id != order.cliente_id:
        return None
    if not invoice and not eligible(db, sale):
        return None
    return dict(venta_id=sale.id, cliente_id=order.cliente_id,
                estado=invoice.estado if invoice else None)
