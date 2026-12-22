"""Solo transporte local y elegibilidad. No se emiten documentos fiscales."""
from decimal import Decimal
from types import SimpleNamespace

import httpx
import pytest

from app.core.config import settings
from app.modules.invoices.notifications import send_notice
from app.modules.payments.model import Payment
from .test_workflows import confirm, invoice_data, payment, post, sale


@pytest.mark.parametrize("code,body,accepted", [
    (200, {"id": "accepted-test"}, True),
    (200, {}, False),
    (429, {}, False),
    (503, {}, False),
])
def test_resend_message(monkeypatch, code, body, accepted):
    monkeypatch.setattr(settings, "resend_api_key", "synthetic")
    monkeypatch.setattr(settings, "correo_remitente", "noreply@example.com")
    keys = []
    def request(url, **kwargs):
        assert url == "https://api.resend.com/emails"
        message = kwargs["json"]
        assert message["to"] == ["receiver@example.com"]
        assert set(message) == {"from", "to", "subject", "text"}
        assert "venta #77" in message["text"]
        keys.append(kwargs["headers"]["Idempotency-Key"])
        return httpx.Response(code, json=body)

    monkeypatch.setattr(httpx, "post", request)
    notice = SimpleNamespace(id=32, venta_id=77, email_fiscal="receiver@example.com")
    assert send_notice(notice) is accepted
    assert send_notice(notice) is accepted
    assert keys == ["factura-test-32-emitida"] * 2


@pytest.mark.parametrize("change", [{"monto": Decimal("1")}, {"moneda": "USD"}, {"estado": "REEMBOLSADO"}])
@pytest.mark.usefixtures('legacy_seed_client')
def test_payment_must_match_invoice(security_client, security_db, headers, change):
    c = security_client
    sid = sale(c, headers)["id"]
    pid = payment(c, headers, sid)["id"]
    assert confirm(c, headers, pid).status_code == 200
    paid = security_db.get(Payment, pid)
    for key, value in change.items():
        setattr(paid, key, value)
    security_db.commit()
    assert post(c, headers, "/facturas", invoice_data(sid), uid=3).status_code == 409
