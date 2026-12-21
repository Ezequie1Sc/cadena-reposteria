"""Contrato real de Checkout Pro vía Orders API (respuestas observadas en Sandbox, 2026-12-21).

- Consulta detallada GET /v1/orders/{id}: sin total_paid_amount mientras no hay cobros.
- Búsqueda GET /v1/orders?external_reference=...: parcial, sin total_paid_amount,
  country_code, status_detail ni checkout_url.
"""
import json
import logging
from decimal import Decimal

import httpx
import pytest
from fastapi import HTTPException
from sqlalchemy import func, select

from app.modules.mobile.model import mp_attempt, mp_event
from app.modules.payments import checkout, mercado_pago, mp_orders
from app.modules.payments.model import Payment
from app.modules.tickets.model import Ticket
from app.shared.commerce import utcnow
from .test_checkout_pro import notify, order  # noqa: F401  (fixture reutilizada)
from .test_mobile import commerce, expect  # noqa: F401

CHECKOUT_URL = "https://www.mercadopago.com.mx/checkout/v1/redirect?pref_id=ORDTST01REAL"


def detail(body, oid="ORDTST01MAD9CVGC9FV0THVF0X8CT74B", **changes):
    """Forma de la consulta detallada: sin total_paid_amount y sin transacciones."""
    data = dict(id=oid, type="online", processing_mode="manual",
                external_reference=body["external_reference"], total_amount=body["total_amount"],
                user_id="10", currency="MXN", country_code="MEX", integration_data={"application_id": "99"},
                status="created", status_detail="created", last_updated_date=utcnow().isoformat(),
                checkout_url=CHECKOUT_URL)
    data.update(changes)
    return {k: v for k, v in data.items() if v is not None}


def search_item(full):
    """Forma de la búsqueda: faltan total_paid_amount, country_code, status_detail y checkout_url."""
    return {k: v for k, v in full.items() if k not in {"country_code", "status_detail", "checkout_url"}}


@pytest.fixture
def provider(monkeypatch):
    """Mercado Pago simulado: registra cada llamada y responde según `state`."""
    state = {"created": None, "detail": None, "creation": "detail", "detail_status": 200}
    calls = []

    def transport(req):
        calls.append((req.method, req.url.path))
        if req.method == "POST":
            assert req.url.path == "/v1/orders"
            body = json.loads(req.content)
            state["created"] = detail(body)
            state["detail"] = dict(state["created"])
            reply = search_item(state["created"]) if state["creation"] == "partial" else state["created"]
            return httpx.Response(201, json=reply)
        if req.url.path == "/v1/orders":
            return httpx.Response(200, json={"data": [search_item(state["detail"])], "paging": {"total": 1}})
        assert req.url.path == "/v1/orders/" + state["detail"]["id"]
        return httpx.Response(state["detail_status"], json=state["detail"])

    with httpx.Client(base_url="https://api.mercadopago.com", transport=httpx.MockTransport(transport)) as c:
        monkeypatch.setattr(mercado_pago, "client", c)
        monkeypatch.setattr(mp_orders.logger, "disabled", False)
        yield state, calls


def posts(calls):
    return [c for c in calls if c[0] == "POST"]


def test_creation_without_total_paid_amount_opens_hosted_checkout(order, commerce, provider):
    _, calls = provider
    result = expect(commerce("POST", order[1], key="pro-sin-total-pagado"))
    assert result["accion"] == "ABRIR_CHECKOUT" and result["checkout_url"] == CHECKOUT_URL
    assert calls == [("POST", "/v1/orders")]


def test_partial_creation_response_reads_detailed_order(order, commerce, provider, security_db):
    state, calls = provider
    state["creation"] = "partial"
    result = expect(commerce("POST", order[1], key="pro-respuesta-parcial"))
    # checkout_url proviene de la consulta detallada auténtica, no de la respuesta parcial.
    assert result["checkout_url"] == CHECKOUT_URL
    assert calls == [("POST", "/v1/orders"), ("GET", "/v1/orders/" + state["detail"]["id"])]
    row = security_db.execute(select(mp_attempt)).mappings().one()
    assert row["orden_externa"] == state["detail"]["id"]


def test_failed_validation_keeps_creando_and_recovers_without_second_order(order, commerce, provider, security_db):
    """Escenario del pago 22: la order existe en Mercado Pago, pero no se pudo validar localmente."""
    state, calls = provider
    state["creation"], state["detail_status"] = "partial", 500
    assert commerce("POST", order[1], key="pro-recuperacion").status_code == 503
    row = security_db.execute(select(mp_attempt)).mappings().one()
    assert row["estado"] == "CREANDO" and row["orden_externa"] is None and row["checkout_url"] is None
    state["detail_status"] = 200
    recovered = expect(commerce("POST", order[1], key="pro-recuperacion"))
    assert recovered["checkout_url"] == CHECKOUT_URL
    assert len(posts(calls)) == 1, "la recuperación nunca crea otra order"
    assert ("GET", "/v1/orders") in calls
    security_db.expire_all()
    row = security_db.execute(select(mp_attempt)).mappings().one()
    assert row["orden_externa"] == state["detail"]["id"]


def test_official_reconciliation_recovers_creando_attempt_without_post(order, commerce, provider, security_db):
    state, calls = provider
    state["creation"], state["detail_status"] = "partial", 500
    assert commerce("POST", order[1], key="pro-conciliacion").status_code == 503
    pid = security_db.scalar(select(Payment.id))
    state["detail_status"] = 200
    state["detail"].update(status="canceled", status_detail="expired")
    calls.clear()
    checkout.reconcile_attempt(security_db, pid)
    assert posts(calls) == []
    assert calls[0] == ("GET", "/v1/orders") and calls[-1] == ("GET", "/v1/orders/" + state["detail"]["id"])
    assert security_db.scalar(select(func.count()).select_from(mp_event)) == 1
    assert security_db.scalar(select(func.count()).select_from(Ticket)) == 0
    security_db.expire_all()
    assert security_db.get(Payment, pid).estado != "APROBADO"


def test_valid_webhook_for_created_order(order, commerce, provider, security_client):
    state, _ = provider
    expect(commerce("POST", order[1], key="pro-webhook"))
    assert notify(security_client, resource=state["detail"]["id"]).is_success
    assert expect(commerce("GET", order[1]))["estado"] == "PENDIENTE"


def test_expired_order_webhook_closes_without_charge(order, commerce, provider, security_client, security_db):
    state, _ = provider
    expect(commerce("POST", order[1], key="pro-expirada"))
    state["detail"].update(status="canceled", status_detail="expired", last_updated_date=utcnow().isoformat())
    assert notify(security_client, resource=state["detail"]["id"]).is_success
    assert expect(commerce("GET", order[1]))["estado"] != "APROBADO"
    assert security_db.scalar(select(func.count()).select_from(Ticket)) == 0


def test_processed_order_without_total_paid_amount_is_never_approved(order, commerce, provider,
                                                                     security_client, security_db):
    state, _ = provider
    expect(commerce("POST", order[1], key="pro-sin-evidencia"))
    amount = state["detail"]["total_amount"]
    state["detail"].update(status="processed", status_detail="accredited", last_updated_date=utcnow().isoformat(),
                           transactions={"payments": [dict(id="PAY1", amount=amount, paid_amount=amount,
                                                           status="processed", status_detail="accredited")]})
    assert notify(security_client, resource=state["detail"]["id"]).is_success
    assert expect(commerce("GET", order[1]))["estado"] != "APROBADO"
    assert security_db.scalar(select(func.count()).select_from(Ticket)) == 0


def test_processed_order_with_complete_evidence_is_approved(order, commerce, provider, security_client, security_db):
    state, _ = provider
    expect(commerce("POST", order[1], key="pro-aprobada"))
    amount = state["detail"]["total_amount"]
    state["detail"].update(status="processed", status_detail="accredited", total_paid_amount=amount,
                           last_updated_date=utcnow().isoformat(),
                           transactions={"payments": [dict(id="PAY1", amount=amount, paid_amount=amount,
                                                           status="processed", status_detail="accredited")]})
    assert notify(security_client, resource=state["detail"]["id"]).is_success
    assert expect(commerce("GET", order[1]))["estado"] == "APROBADO"
    assert security_db.scalar(select(func.count()).select_from(Ticket)) == 1


@pytest.mark.parametrize("field,value", [
    ("integration_data", {"application_id": "1207026765573677"}),
    ("user_id", "3901709999"),
    ("currency", "USD"),
    ("country_code", "ARG"),
])
def test_wrong_identity_is_rejected_and_logged_without_sensitive_data(order, commerce, provider, monkeypatch,
                                                                       caplog, field, value):
    state, calls = provider
    original = detail

    def tampered(body, **kw):
        return original(body, **{field: value, **kw})

    monkeypatch.setattr(f"{__name__}.detail", tampered)
    with caplog.at_level(logging.WARNING, logger=mp_orders.logger.name):
        response = commerce("POST", order[1], key="pro-identidad-" + field)
    assert response.status_code == 503 and response.json()["detail"] == "Order no verificable"
    assert "result=identity_mismatch product=CHECKOUT_PRO" in caplog.text
    assert len(posts(calls)) == 1
    assert "user3@example.com" not in caplog.text and "dg-" not in caplog.text


def test_contract_violation_logs_field_names_only(caplog, monkeypatch):
    monkeypatch.setattr(mp_orders.logger, "disabled", False)
    partial = search_item(detail({"external_reference": "dg-secreto", "total_amount": "1750.00"}))
    with caplog.at_level(logging.WARNING, logger=mp_orders.logger.name), pytest.raises(HTTPException) as exc:
        mp_orders.parse(partial, product="CHECKOUT_PRO", operation="consulta")
    assert exc.value.status_code == 503
    assert "product=CHECKOUT_PRO operation=consulta fields=country_code,status_detail" in caplog.text
    assert "dg-secreto" not in caplog.text and "1750" not in caplog.text


def test_checkout_api_native_contract_is_unchanged():
    """Checkout API sigue exigiendo total_paid_amount: el modelo flexible es solo de Checkout Pro."""
    data = detail({"external_reference": "dg-x", "total_amount": "10.00"})
    with pytest.raises(HTTPException):
        mp_orders.parse(data)
    with pytest.raises(HTTPException):
        mp_orders.parse(data, product="CHECKOUT_API")
    assert mp_orders.parse(data, product="CHECKOUT_PRO").total_paid_amount is None
    native = mp_orders.parse({**data, "total_paid_amount": "0.00"})
    assert type(native) is mp_orders.OrderSnapshot


def test_closed_without_charge_requires_provider_evidence():
    base = detail({"external_reference": "dg-x", "total_amount": "10.00"}, status="canceled", status_detail="expired")
    assert mp_orders.parse(base, product="CHECKOUT_PRO").closed_without_charge()
    pending_payment = {**base, "transactions": {"payments": [dict(id="PAY1", amount="10.00", paid_amount=None,
                                                                  status="failed", status_detail="expired")]}}
    # Sin total_paid_amount, una transacción registrada impide concluir que no hubo cargo.
    assert not mp_orders.parse(pending_payment, product="CHECKOUT_PRO").closed_without_charge()
    paid = {**base, "total_paid_amount": "0.00", "transactions": {"payments": [dict(
        id="PAY1", amount="10.00", paid_amount="10.00", status="processed", status_detail="accredited")]}}
    assert not mp_orders.parse(paid, product="CHECKOUT_PRO").closed_without_charge()
    assert mp_orders.parse({**base, "total_paid_amount": "0.00"}, product="CHECKOUT_PRO").closed_without_charge()
    assert Decimal(base["total_amount"]) == Decimal("10.00")
