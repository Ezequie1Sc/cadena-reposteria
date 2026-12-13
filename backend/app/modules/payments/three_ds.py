"""Checkout API Orders 3DS 2.0. The challenge URL exists only in the HTTP exchange."""
from datetime import timedelta, timezone
from html import escape
import re
from urllib.parse import urlsplit

from fastapi import HTTPException
from fastapi.responses import HTMLResponse
from pydantic import AwareDatetime, TypeAdapter, ValidationError

from app.shared.commerce import utcnow
from . import mp_orders

# Requires Android iframe and lifecycle homologation. No environment override.
MOBILE_VALIDATED = False
HOST = "www.mercadopago.com.mx"


def challenge(data, *, created, sale_due, payment_due, transaction_id, amount):
    order = mp_orders.parse(data)
    payments = order.transactions.payments
    if (order.status != "action_required" or order.status_detail != "pending_challenge"
            or order.total_paid_amount or order.total_amount != amount or len(payments) != 1
            or payments[0].id != transaction_id or payments[0].amount != amount or payments[0].paid_amount
            or payments[0].status not in {"pending", "action_required"}
            or payments[0].status_detail != "pending_challenge"
            or order.transactions.refunds or order.transactions.chargebacks):
        raise HTTPException(409, "Desafío no aplicable")
    try:
        security = data["transactions"]["payments"][0]["payment_method"]["transaction_security"]
        url = security["url"]
        if (not isinstance(url, str) or not url.isascii() or not url.isprintable()
                or "\\" in url or " " in url or len(url) > 8192):
            raise ValueError
        parts = urlsplit(url)
        if (parts.scheme != "https" or parts.netloc != HOST or parts.fragment
                or not re.fullmatch(r"/auth/card/validation/pages/remedies/[A-Za-z0-9_-]{1,128}", parts.path)
                or security.get("validation", "on_fraud_risk") != "on_fraud_risk"
                or security.get("liability_shift", "required") != "required"):
            raise ValueError
        origin = TypeAdapter(AwareDatetime).validate_python(data["created_date"])
    except (KeyError, IndexError, ValueError, TypeError, AttributeError, ValidationError):
        raise HTTPException(503, "Desafío no verificable") from None
    now = utcnow()
    if not all((created, sale_due, payment_due)) or origin > now:
        raise HTTPException(409, "Vigencia no verificable")
    # Neither a webhook update nor reloading the page renews the 40 minute window.
    start, sale_end, pay_end = (d.replace(tzinfo=d.tzinfo or timezone.utc)
                                for d in (created, sale_due, payment_due))
    end = min(min(start, origin) + timedelta(minutes=40), sale_end, pay_end)
    if now >= end or start > now:
        raise HTTPException(409, "Ventana de autenticación cerrada")
    return HTMLResponse(
        '<!doctype html><meta name="viewport" content="width=device-width,initial-scale=1">'
        '<iframe title="Autenticación bancaria" width="100%" height="600" '
        f'referrerpolicy="no-referrer" src="{escape(url, quote=True)}"></iframe>',
        headers={"Cache-Control": "private, no-store", "Referrer-Policy": "no-referrer",
                 "X-Content-Type-Options": "nosniff", "X-3DS-Expires-At": end.isoformat(),
                 "Content-Security-Policy": f"default-src 'none'; frame-src https://{HOST}; "
                                            "frame-ancestors 'none'; base-uri 'none'; form-action 'none'"})
