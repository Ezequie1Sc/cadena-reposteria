"""Cliente HTTP de Checkout Pro y autenticación de notificaciones de pago."""
import hashlib
import hmac
import json
import logging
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
logger = logging.getLogger(__name__)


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


def request(method, path, *, idempotency_key=None, expected_type=dict, profile=None, **kwargs):
    if profile is None:
        raise HTTPException(503, "Perfil financiero sin configurar")
    started = time.monotonic()
    status = None
    try:
        response = client.request(method, path, headers={
            "Authorization": f"Bearer {profile.access_token.get_secret_value()}",
            "Content-Type": "application/json",
            **({"X-Idempotency-Key": idempotency_key} if idempotency_key else {}),
        }, **kwargs)
        status = response.status_code
        response.raise_for_status()
        data = json.loads(response.content, parse_float=Decimal)
        if not isinstance(data, expected_type):
            raise ValueError
        return data
    except (httpx.HTTPError, ValueError) as exc:
        family = ("cards" if path.startswith("/v1/customers/") and "/cards" in path
                  else "customers" if path.startswith("/v1/customers")
                  else "orders" if path.startswith("/v1/orders") else "other")
        reason = ("timeout" if isinstance(exc, httpx.TimeoutException) else
                  "transport" if status is None else "invalid_response")
        if isinstance(exc, httpx.HTTPStatusError):
            reason = "http_error"
            try:
                body = response.json()
                for field in ("error", "reason", "code"):
                    if isinstance(body, dict) and body.get(field) in (
                        "invalid_token", "token_expired", "token_already_used", "unauthorized",
                        "invalid_card_token", "customer_not_found", "invalid_access_token",
                        "invalid_credentials", "invalid_application_id", "bad_request",
                    ):
                        reason = body[field]
                        break
            except ValueError:
                pass
        logger.warning("event=mp_failure api=%s http=%s reason=%s", family, status, reason)
        raise HTTPException(503, "Mercado Pago no confirmó la operación") from None
    finally:
        logger.info("event=provider_request product=%s integration=%s method=%s http=%s duration_ms=%d",
                    "orders" if path.startswith("/v1/orders") else "preferences_or_payments",
                    profile.product,
                    method, status, (time.monotonic() - started) * 1000)


def checkout_link(url):
    def reject(cause):
        logger.warning("event=checkout_url_validation result=%s", cause)
        raise HTTPException(503, "Enlace de checkout inválido")

    if url is None or url == "":
        reject("missing")
    if (not isinstance(url, str) or len(url) > 2048 or not url.isascii()
            or not url.isprintable() or " " in url or "\\" in url):
        reject("malformed")
    try:
        parts = urlsplit(url)
    except ValueError:
        reject("malformed")
    if not parts.scheme or not parts.netloc:
        reject("malformed")
    if parts.scheme != "https" or parts.netloc not in {"www.mercadopago.com.mx", "www.mercadopago.com"}:
        reject("unauthorized")
    return url


hmac_logger = logging.getLogger("dulcegestion.payments.webhook_hmac")
if not hmac_logger.handlers:
    # Uvicorn solo configura sus propios loggers: sin handler, INFO se perdería en Render.
    _hmac_handler = logging.StreamHandler()
    _hmac_handler.setFormatter(logging.Formatter("%(levelname)s %(name)s %(message)s"))
    hmac_logger.addHandler(_hmac_handler)
    hmac_logger.setLevel(logging.INFO)
    hmac_logger.propagate = False


def log_hmac(category, profile, **fields):
    """Registra solo metadatos no sensibles; nunca secreto, firma, manifiesto ni identificadores."""
    extra = "".join(f" {k}={v}" for k, v in fields.items())
    level = logging.INFO if category == "valid" else logging.WARNING
    hmac_logger.log(level, "webhook_hmac category=%s profile=%s%s", category, profile or "unknown", extra)


def verify_signature(resource, request_id, signature, *, secret, log_profile=None, diagnose=None):
    def reject(category, detail="Firma inválida", **fields):
        log_hmac(category, log_profile, secret_configured=bool(secret and isinstance(secret, str)), **fields)
        raise HTTPException(401, detail)

    if not secret or not isinstance(secret, str):
        reject("secret_missing")
    if len(signature) > 512:
        reject("signature_malformed")
    resource_ok = re.fullmatch(r"(?:[0-9]{1,32}|ORD[A-Z0-9]{1,61})", resource)
    request_ok = re.fullmatch(r"[a-zA-Z0-9_-]{1,160}", request_id)
    if not (resource_ok and request_ok):
        reject("resource_invalid" if not resource_ok else "request_id_invalid", "Notificación inválida",
               request_id_len=len(request_id))
    fields = [part.strip().partition("=") for part in signature.split(",")]
    values = {k: v for k, _, v in fields}
    ts, digest = values.get("ts", ""), values.get("v1", "")
    if len(fields) != len(values) or not re.fullmatch(r"[0-9a-f]{64}", digest):
        reject("signature_malformed")
    if not re.fullmatch(r"[0-9]{10}|[0-9]{13}", ts):
        reject("timestamp_invalid")
    seconds = int(ts) / (1000 if len(ts) == 13 else 1)
    delta = time.time() - seconds
    skew = round(delta)
    kind = "order" if resource.startswith("ORD") else "numeric"
    if abs(delta) > 300:
        reject("timestamp_expired", ts_format=len(ts), skew_s=skew, resource_kind=kind)
    # Mercado Pago signs alphanumeric resource ids in lowercase: "Aunque el parámetro data.id se
    # retorna en la notificación con caracteres alfanuméricos en mayúscula, para utilizarlo en el
    # proceso de validación de la notificación será necesario enviarlo en minúscula"
    # (developers/es/docs/wallet-connect/notifications). Only the signed manifest is normalized;
    # callers keep the original id for GET /v1/orders/{id}. Numeric ids are unaffected.
    manifest = f"id:{resource.lower()};request-id:{request_id};ts:{ts};"
    expected = hmac.new(secret.encode(), manifest.encode(), hashlib.sha256)
    if not hmac.compare_digest(expected.hexdigest(), digest):
        if diagnose is not None:  # V3.6.7 temporal: solo observa, el rechazo es incondicional.
            try:
                diagnose(resource=resource, request_id=request_id, ts=ts, digest=digest, secret=secret, log=log_hmac)
            except Exception:
                pass
        reject("hmac_mismatch", ts_format=len(ts), skew_s=skew, request_id_len=len(request_id), resource_kind=kind)
    log_hmac("valid", log_profile, secret_configured=True, ts_format=len(ts), skew_s=skew, resource_kind=kind)
