"""Avisos de emisión externa. Nunca adjuntar datos fiscales ni documentos."""
import logging

from fastapi import HTTPException
from sqlalchemy import select

from app.core.config import settings
from app.modules.administracion.mail import send_resend
from app.modules.invoices.model import Invoice
from app.modules.invoices.repository import eligible
from app.modules.sales.model import Sale
from app.shared.commerce import record
from app.shared.commerce_models import CommercialEvent

ACCEPTED = "Aviso de factura aceptado por Resend"


def notified(db, invoice_id):
    return db.scalar(select(CommercialEvent.id).where(
        CommercialEvent.recurso == "FACTURA", CommercialEvent.recurso_id == invoice_id,
        CommercialEvent.origen == "SISTEMA", CommercialEvent.motivo == ACCEPTED,
    )) is not None


def send_notice(invoice):
    if not settings.resend_api_key or not settings.correo_remitente or not invoice.email_fiscal:
        return False
    response = send_resend({
        "to": [invoice.email_fiscal],
        "subject": "DulceGestión · Factura disponible",
        "text": (f"Tu factura de la venta #{invoice.venta_id} ya fue emitida. "
                 "Puedes consultar el estado en DulceGestión. "
                 "Para obtener los archivos fiscales, contacta a la repostería."),
    }, f"factura-{settings.app_env}-{invoice.id}-emitida")
    if not response.is_success:
        return False
    identifier = response.json().get("id")
    return isinstance(identifier, str) and bool(identifier.strip())


def notify(db, invoice_id):
    # Transacción independiente de la emisión ya confirmada. Serializa los reintentos.
    try:
        invoice = db.scalar(select(Invoice).where(Invoice.id == invoice_id)
                            .with_for_update().execution_options(populate_existing=True))
        if (not invoice or invoice.estado != "EMITIDA" or not invoice.uuid
                or not invoice.fecha_emision or not invoice.proveedor or not invoice.referencia_proveedor):
            raise HTTPException(409, "La solicitud no tiene una emisión externa disponible")
        sale = db.get(Sale, invoice.venta_id)
        if not sale or sale.cliente_id != invoice.cliente_id or not eligible(db, sale):
            raise HTTPException(409, "La venta ya no es facturable")
        if notified(db, invoice_id):
            db.commit()
            return True
        if send_notice(invoice):
            record(db, "FACTURA", invoice, None, invoice.estado, ACCEPTED)
            db.commit()
            return True
    except HTTPException:
        db.rollback()
        raise
    except Exception:
        # No exponer el cuerpo de Resend ni registrar el correo del receptor.
        pass
    db.rollback()
    logging.getLogger(__name__).warning("event=invoice_notice_pending invoice_id=%s", invoice_id)
    return False
