import logging
from datetime import timedelta
from decimal import Decimal
from types import SimpleNamespace

import httpx
import pytest
from fastapi import HTTPException
from pydantic import SecretStr

from app.core.config import settings
from app.core.payment_profiles import LEGACY_APP, SANDBOX_APP, SANDBOX_SELLER, PaymentProfileRegistry
from app.modules.payments import mercado_pago, three_ds
from app.shared.commerce import utcnow


@pytest.mark.parametrize("change", ["valid", "expired", "sale", "payment", "host", "scheme", "path",
                                    "wrong_transaction", "extra", "paid", "missing", "future"])
def test_3ds_window_and_origin(change, monkeypatch, caplog):
    now = utcnow()
    monkeypatch.setattr(three_ds, "utcnow", lambda: now)
    url = "https://www.mercadopago.com.mx/auth/card/validation/pages/remedies/qa?guest_token=secretFixture"
    if change == "host":
        url = url.replace(".mx", ".mx.attacker.invalid")
    if change == "scheme":
        url = url.replace("https", "http")
    if change == "path":
        url = url.replace("remedies", "redirect")
    payment = dict(id="PAY1", amount=20, status="action_required", status_detail="pending_challenge",
                   payment_method={"transaction_security":{"url":url}})
    data = dict(id="ORD365", type="online", processing_mode="automatic", country_code="MEX",
                currency="MXN", user_id=1, integration_data={}, total_amount=20,
                total_paid_amount=int(change == "paid"), created_date=now+timedelta(seconds=int(change=="future")),
                last_updated_date=now, status="action_required", status_detail="pending_challenge",
                transactions={"payments":[payment]*(2 if change=="extra" else 1)})
    if change == "missing":
        del payment["payment_method"]
    def launch():
        return three_ds.challenge(data, created=now-timedelta(minutes=40 if change=="expired" else 1),
            sale_due=now+timedelta(minutes=0 if change=="sale" else 50),
            payment_due=now+timedelta(minutes=0 if change=="payment" else 45),
            transaction_id="other" if change=="wrong_transaction" else "PAY1", amount=Decimal(20))
    if change == "valid":
        r = launch()
        assert r.headers["X-3DS-Expires-At"] == (now+timedelta(minutes=39)).isoformat()
        assert "no-store" in r.headers["Cache-Control"] and b"<iframe" in r.body
        assert "frame-ancestors 'none'" in r.headers["Content-Security-Policy"]
    else:
        with pytest.raises(HTTPException) as error:
            launch()
        assert error.value.status_code in {409, 503}
        assert "secretFixture" not in str(error.value)
    assert "secretFixture" not in caplog.text


@pytest.mark.parametrize("path,family", [("/v1/customers","customers"),
    ("/v1/customers/qa/cards","cards"), ("/v1/orders","orders")])
def test_redacted_failure(path, family, monkeypatch, caplog):
    # Alembic fileConfig disables existing loggers in the pytest process.
    # Isolate the sink, preserving the real formatting and both redaction assertions.
    logger = logging.Logger(mercado_pago.logger.name, level=logging.INFO)
    logger.addHandler(caplog.handler)
    monkeypatch.setattr(mercado_pago, "logger", logger)

    def respond(request):
        return httpx.Response(400, json={"reason":"invalid_token","message":"PRIVATE_FIXTURE"})
    profile = SimpleNamespace(access_token=SecretStr("PRIVATE_FIXTURE"), product="CHECKOUT_API")
    with httpx.Client(base_url="https://example.invalid", transport=httpx.MockTransport(respond)) as client:
        monkeypatch.setattr(mercado_pago, "client", client)
        with pytest.raises(HTTPException) as error:
            mercado_pago.request("GET", path, profile=profile)
        assert f"api={family} http=400 reason=invalid_token" in caplog.text
        assert "PRIVATE_FIXTURE" not in caplog.text + str(error.value)


def test_sandbox_identity_fails_closed(monkeypatch):
    monkeypatch.setattr(settings, "app_env", "staging")
    monkeypatch.setattr(settings, "mercado_pago_environment", "test")
    monkeypatch.setattr(settings, "mp_native_public_key", "APP_USR-synthetic")
    monkeypatch.setattr(settings, "mp_native_access_token", SecretStr("APP_USR-synthetic"))
    monkeypatch.setattr(settings, "mp_native_webhook_secret", SecretStr("synthetic"))
    monkeypatch.setattr(settings, "mp_native_collector_id", SANDBOX_SELLER)
    monkeypatch.setattr(settings, "mp_native_application_id", LEGACY_APP)
    with pytest.raises(HTTPException):
        PaymentProfileRegistry.resolve(settings, "CHECKOUT_API")
    monkeypatch.setattr(settings, "mp_native_application_id", SANDBOX_APP)
    assert PaymentProfileRegistry.resolve(settings, "CHECKOUT_API").application_id == SANDBOX_APP
    monkeypatch.setattr(settings, "mp_native_collector_id", 999)
    with pytest.raises(HTTPException):
        PaymentProfileRegistry.resolve(settings, "CHECKOUT_API")
