from html import escape
from uuid import uuid4
from sqlalchemy import select, func
from app.modules.tickets.model import Ticket
from app.modules.tickets.repository import get_ticket, for_sale
from app.modules.tickets.schemas import TicketResponse
from app.modules.sales.repository import get_sale
from app.modules.payments.model import Payment, PaymentMethod
from app.modules.branches.model import Branch
from app.shared.commerce import atomic
from app.core.config import settings

DEMO_NOTICE = (
    "Documento de demostración sin valor comercial ni fiscal. "
    "Los pagos electrónicos se simulan con Mercado Pago Sandbox."
)


def _demo():
    # Staging es el ambiente integral de demostración; producción conserva el ticket comercial.
    return settings.app_env == "staging"


def _payment_label(payment):
    if not _demo():
        return ""
    if payment.proveedor == "MERCADO_PAGO":
        return " — Pago electrónico simulado (Mercado Pago Sandbox)"
    return " — Pago registrado en demostración, sin cargo electrónico"



def present(db, ticket, sale):
    return present_page(db, [(ticket, sale)])[0]


def present_page(db, pairs):
    from collections import defaultdict
    from app.modules.pos.model import receipt, refund
    from app.modules.mobile.model import quote, dispatch

    if not pairs:
        return []
    sale_ids = [sale.id for _, sale in pairs]
    order_ids = [sale.pedido_id for _, sale in pairs if sale.pedido_id is not None]
    branch_names = dict(
        db.execute(
            select(Branch.id, Branch.nombre).where(
                Branch.id.in_({s.sucursal_id for _, s in pairs})
            )
        ).all()
    )
    payments = defaultdict(list)
    for payment, name in db.execute(
        select(Payment, PaymentMethod.nombre)
        .join(PaymentMethod)
        .where(Payment.venta_id.in_(sale_ids))
        .order_by(Payment.id)
    ):
        payments[payment.venta_id].append((payment, name))
    receipts = {
        row.venta_id: row
        for row in db.execute(select(receipt).where(receipt.c.venta_id.in_(sale_ids)))
    }
    returns = (
        dict(
            db.execute(
                select(refund.c.venta_id, func.sum(refund.c.importe))
                .where(refund.c.venta_id.in_(sale_ids))
                .group_by(refund.c.venta_id)
            ).all()
        )
        if receipts
        else {}
    )
    mobile = (
        {
            row["pedido_id"]: row
            for row in db.execute(
                select(dispatch, quote.c.oferta)
                .join(quote)
                .where(dispatch.c.pedido_id.in_(order_ids))
            ).mappings()
        }
        if order_ids
        else {}
    )
    return [
        _document(
            ticket,
            sale,
            payments[sale.id],
            receipts.get(sale.id),
            mobile.get(sale.pedido_id),
            returns.get(sale.id, 0),
            branch_names[sale.sucursal_id],
        )
        for ticket, sale in pairs
    ]


def _document(ticket, sale, pairs, pos, mobile, returned, branch_name):
    payments = [p for p, _ in pairs]
    return TicketResponse(
        modalidad=mobile["oferta"]["modalidad"] if mobile else None,
        costo_envio=mobile["oferta"]["envio"] if mobile else None,
        comercio=pos.comercio if pos else None,
        empleado=pos.empleado if pos else None,
        sesion_id=pos.sesion_id if pos else None,
        efectivo_recibido=pos.recibido
        if pos
        else mobile["recibido"]
        if mobile
        else None,
        cambio=pos.cambio if pos else mobile["cambio"] if mobile else None,
        id=ticket.id,
        numero_ticket=ticket.numero_ticket,
        fecha_emision=ticket.fecha_emision,
        venta=sale,
        metodos={p.metodo_pago_id: name for p, name in pairs},
        devolucion_acumulada=returned
        if pos
        else sum(p.monto for p in payments if p.estado == "REEMBOLSADO"),
        sucursal_nombre=pos.sucursal if pos else branch_name,
        pagos=payments,
        pagado=sale.estado == "CONFIRMADA"
        and any(p.estado == "APROBADO" for p in payments),
        **({"aviso": DEMO_NOTICE} if _demo() else {}),
    )


@atomic
def generate(db, actor, sale_id):
    sale = get_sale(db, actor, sale_id, lock=True)
    ticket = for_sale(db, sale_id)
    if ticket is None:
        ticket = Ticket(venta_id=sale_id, numero_ticket="TIC-" + uuid4().hex.upper())
        db.add(ticket)
        db.flush()
    return present(db, ticket, sale)


def retrieve(db, actor, ticket_id):
    ticket, sale = get_ticket(db, actor, ticket_id)
    return present(db, ticket, sale)


def printable(ticket):
    rows = "".join(
        f"<tr><td>{escape(d.producto_nombre or 'Producto ' + str(d.producto_id))}</td><td>{d.cantidad}</td><td>{d.precio_unitario:.2f}</td><td>{d.subtotal:.2f}</td></tr>"
        for d in ticket.venta.detalles
    )
    payments = "".join(
        f"<li>{escape(ticket.metodos.get(p.metodo_pago_id, str(p.metodo_pago_id)))}: {escape(p.estado)} — {p.monto:.2f} MXN — Referencia: {escape(p.referencia or 'Sin referencia')}{escape(_payment_label(p))}</li>"
        for p in ticket.pagos
    )
    return f"""<!doctype html><html lang="es"><meta charset="utf-8"><title>{escape(ticket.numero_ticket)}</title>
    <style>body{{font:16px sans-serif;max-width:760px;margin:2rem auto}}table{{width:100%;border-collapse:collapse}}td,th{{padding:8px;border-bottom:1px solid #ddd}}@media print{{body{{margin:0}}}}</style>
    {"<p><strong>DEMOSTRACIÓN · SIN VALOR COMERCIAL</strong></p>" if _demo() else ""}<p>{escape(ticket.comercio or "")} · {escape(ticket.empleado or "")}</p><h1>Ticket {escape(ticket.numero_ticket)}</h1><p>{escape(ticket.sucursal_nombre)} · {ticket.fecha_emision.isoformat()}</p>
    <p>Venta {escape(ticket.venta.numero_venta)} · Pedido {ticket.venta.pedido_id or "No aplica"} · Estado {ticket.venta.estado}</p>
    <h2>{"PAGADO" if ticket.pagado else "NO PAGADO / CANCELADO"}</h2>
    <table><tr><th>Producto</th><th>Cantidad</th><th>Precio MXN</th><th>Importe MXN</th></tr>{rows}</table>
    <p>{escape(ticket.modalidad or "")} · Envío: {ticket.costo_envio or 0:.2f} MXN</p><p>Subtotal: {ticket.venta.subtotal:.2f} · Descuento: {ticket.venta.descuento:.2f} · Total: {ticket.venta.total:.2f} MXN</p>
    {f"<p>Recibido: {ticket.efectivo_recibido:.2f} · Cambio: {ticket.cambio:.2f} MXN</p>" if ticket.cambio is not None else ""}<p>Devoluciones registradas: {ticket.devolucion_acumulada:.2f} MXN</p><ul>{payments}</ul><p>{ticket.aviso}</p></html>"""
