"""Cliente HTTP de Checkout Pro y autenticación de notificaciones de pago."""
import hashlib
import hmac
import json
import re
import time
from decimal import Decimal
from urllib.parse import urlsplit

import httpx
from fastapi import HTTPException
from pydantic import AwareDatetime, BaseModel, Field, ValidationError

from app.core.config import settings


client = httpx.Client(base_url="https://api.mercadopago.com", timeout=8,
                      limits=httpx.Limits(max_connections=12, max_keepalive_connections=4))


class PaymentSnapshot(BaseModel):
    id: int | str
    date_last_updated: AwareDatetime
    status: str
    collector_id: int
    currency_id: str
    transaction_amount: Decimal = Field(ge=0)
    transaction_amount_refunded: Decimal = Field(default=Decimal(0), ge=0)
    external_reference: str | None = None
    metadata: dict | None = None


def snapshot(data):
    try:
        return PaymentSnapshot.model_validate(data)
    except ValidationError:
        raise HTTPException(503, "Respuesta de pago incompleta") from None


def request(method, path, *, idempotency_key=None, **kwargs):
    try:
        response = client.request(method, path, headers={
            "Authorization": f"Bearer {settings.mercado_pago_access_token}",
            "Content-Type": "application/json",
            **({"X-Idempotency-Key": idempotency_key} if idempotency_key else {}),
        }, **kwargs)
        response.raise_for_status()
        data = json.loads(response.content, parse_float=Decimal)
        if not isinstance(data, dict):
            raise ValueError
        return data
    except (httpx.HTTPError, ValueError):
        raise HTTPException(503, "Mercado Pago no confirmó la operación") from None


def checkout_link(url):
    if not isinstance(url, str) or len(url) > 2048:
        raise HTTPException(503, "Enlace de checkout inválido")
    try:
        parts = urlsplit(url)
    except ValueError:
        raise HTTPException(503, "Enlace de checkout inválido") from None
    if parts.scheme != "https" or parts.netloc not in {"www.mercadopago.com.mx", "www.mercadopago.com"}:
        raise HTTPException(503, "Enlace de checkout inválido")
    return url


def verify_signature(resource, request_id, signature):
    if len(signature) > 512:
        raise HTTPException(401, "Firma inválida")
    if not (re.fullmatch(r"(?:[0-9]{1,32}|ORD[A-Z0-9]{1,61})", resource) and re.fullmatch(r"[a-zA-Z0-9_-]{1,160}", request_id)):
        raise HTTPException(401, "Notificación inválida")
    fields = [part.strip().partition("=") for part in signature.split(",")]
    values = {k: v for k, _, v in fields}
    ts, digest = values.get("ts", ""), values.get("v1", "")
    if (len(fields) != len(values) or not re.fullmatch(r"[0-9]{10}|[0-9]{13}", ts)
            or not re.fullmatch(r"[0-9a-f]{64}", digest)):
        raise HTTPException(401, "Firma inválida")
    seconds = int(ts) / (1000 if len(ts) == 13 else 1)
    manifest = f"id:{resource};request-id:{request_id};ts:{ts};"
    expected = hmac.new(settings.mercado_pago_webhook_secret.encode(), manifest.encode(), hashlib.sha256)
    if abs(time.time() - seconds) > 300 or not hmac.compare_digest(expected.hexdigest(), digest):
        raise HTTPException(401, "Firma inválida")
