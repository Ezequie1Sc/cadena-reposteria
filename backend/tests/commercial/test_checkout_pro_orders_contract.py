"""Contrato real de Checkout Pro vía Orders API (respuestas observadas en Sandbox, 2026-12-21).

- Consulta detallada GET /v1/orders/{id}: sin total_paid_amount mientras no hay cobros.
- Búsqueda GET /v1/orders?external_reference=...: parcial, sin total_paid_amount,
  country_code, status_detail ni checkout_url.
"""
import json
import logging
from datetime import datetime, timedelta, timezone
from decimal import Decimal

import httpx
import pytest
from fastapi import HTTPException
from sqlalchemy import func, select

from app.modules.mobile.model import mp_attempt, mp_event
from app.modules.payments import checkout, mercado_pago, mp_orders
from app.modules.payments.model import Payment
from app.modules.sales.model import Sale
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
                status="created", last_updated_date=utcnow().isoformat(),
                checkout_url=CHECKOUT_URL)
    data.update(changes)
    return {k: v for k, v in data.items() if v is not None}


def search_item(full):
    """Forma de la búsqueda: faltan total_paid_amount, country_code, status_detail y checkout_url."""
    return {k: v for k, v in full.items() if k not in {"country_code", "status_detail", "checkout_url"}}


@pytest.fixture
def provider(monkeypatch):
    """Mercado Pago simulado: registra cada llamada y responde según `state`."""
    state = {"post_changes": {}, "omit_url": False, "created": None, "detail": None,
             "creation": "detail", "detail_status": 200}
    calls = []

    def transport(req):
        calls.append((req.method, req.url.path))
        if req.method == "POST":
            assert req.url.path == "/v1/orders"
            body = json.loads(req.content)
            state["created"] = detail(body)
            state["detail"] = {**state["created"], **state.get("get_changes", {})}
            reply = search_item(state["created"]) if state["creation"] == "partial" else state["created"]
            if state["omit_url"]:
                state["detail"].pop("checkout_url")
            return httpx.Response(201, json={**reply, **state["post_changes"]})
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


@pytest.mark.parametrize("operation", ["creacion", "consulta_tras_creacion", "consulta"])
def test_sandbox_created_snapshot(operation):
    # POST 201 y ambos GET 200: los tres campos estaban ausentes, no eran null.
    data = detail({"external_reference": "dg-anonimo", "total_amount": "1750.00"})
    assert {"status_detail", "total_paid_amount", "transactions"}.isdisjoint(data)
    hosted = mp_orders.parse(data, product="CHECKOUT_PRO", operation=operation)
    assert hosted.payment_state() == "PENDIENTE"
    assert "status_detail" not in hosted.model_dump(exclude_unset=True)
    assert not mp_orders._needs_detail(data)


def test_creation_without_total_paid_amount_opens_hosted_checkout(order, commerce, provider, security_db):
    state, calls = provider
    result = expect(commerce("POST", order[1], key="pro-sin-total-pagado"))
    assert result["accion"] == "ABRIR_CHECKOUT" and result["checkout_url"] == CHECKOUT_URL
    row = security_db.execute(select(mp_attempt)).mappings().one()
    assert row["orden_externa"] == state["created"]["id"]
    assert row["checkout_url"] == CHECKOUT_URL and row["estado"] == "PENDIENTE"
    assert expect(commerce("POST", order[1], key="pro-sin-total-pagado")) == result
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
    result = expect(commerce("GET", order[1]))
    assert result["estado"] != "APROBADO" and result["checkout_url"] is None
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
    assert "product=CHECKOUT_PRO operation=consulta fields=country_code" in caplog.text
    assert "error_types=missing" in caplog.text and "status_detail=absent" in caplog.text
    assert "dg-secreto" not in caplog.text and "1750" not in caplog.text


def test_null_detail_logs_only_safe_metadata(caplog, monkeypatch):
    monkeypatch.setattr(mp_orders.logger, "disabled", False)
    data = detail({"external_reference": "dg-privado", "total_amount": "1750.00"})
    data.update(status_detail=None, payer={"email": "user@example.org"}, client_token="private-token")
    with caplog.at_level(logging.WARNING, logger=mp_orders.logger.name), pytest.raises(HTTPException):
        mp_orders.parse(data, product="CHECKOUT_PRO")
    assert "fields=status_detail error_types=hosted_status_detail" in caplog.text
    assert "status_detail=null total_paid_amount=absent transactions=absent checkout_url=str" in caplog.text
    for value in ("dg-privado", "1750", "user@example.org", "private-token", CHECKOUT_URL):
        assert value not in caplog.text


def test_checkout_api_native_contract_is_unchanged():
    """Checkout API sigue exigiendo total_paid_amount: el modelo flexible es solo de Checkout Pro."""
    data = detail({"external_reference": "dg-x", "total_amount": "10.00"}, status_detail="created")
    with pytest.raises(HTTPException):
        mp_orders.parse(data)
    with pytest.raises(HTTPException):
        mp_orders.parse(data, product="CHECKOUT_API")
    assert mp_orders.parse(data, product="CHECKOUT_PRO").total_paid_amount is None
    with pytest.raises(HTTPException):
        mp_orders.parse(detail(data, total_paid_amount="0.00"))
    native = mp_orders.parse({**data, "total_paid_amount": "0.00"})
    assert type(native) is mp_orders.OrderSnapshot


def test_closed_without_charge_requires_provider_evidence():
    base = detail({"external_reference": "dg-x", "total_amount": "10.00"}, status="canceled", status_detail="expired")
    assert not mp_orders.parse(base, product="CHECKOUT_PRO").closed_without_charge()
    pending_payment = {**base, "transactions": {"payments": [dict(id="PAY1", amount="10.00", paid_amount=None,
                                                                  status="failed", status_detail="expired")]}}
    # Sin total_paid_amount, una transacción registrada impide concluir que no hubo cargo.
    assert not mp_orders.parse(pending_payment, product="CHECKOUT_PRO").closed_without_charge()
    paid = {**base, "total_paid_amount": "0.00", "transactions": {"payments": [dict(
        id="PAY1", amount="10.00", paid_amount="10.00", status="processed", status_detail="accredited")]}}
    assert not mp_orders.parse(paid, product="CHECKOUT_PRO").closed_without_charge()
    assert not mp_orders.parse({**base, "total_paid_amount": "0.00"}, product="CHECKOUT_PRO").closed_without_charge()
    assert Decimal(base["total_amount"]) == Decimal("10.00")


@pytest.mark.parametrize("changes", [
    {"status_detail": value} for value in (None, {}, 1, [], False, "")
] + [
    {"status": status} for status in ("processed", "failed", "canceled", "refunded", "charged_back",
                                     "processing", "action_required", "unknown")
] + [
    {"total_paid_amount": "10.00"}, {"transactions": None},
    {"transactions": {"payments": [dict(id="PAY", amount="10", status="processed",
                                        status_detail="accredited", paid_amount="10")]}},
    {"transactions": {"chargebacks": [{}]}},
    {"transactions": {"refunds": [dict(id="R", transaction_id="P", amount="10", status="processed")]}},
])
def test_missing_detail_is_limited_to_unpaid_creation(changes):
    base = detail({"external_reference": "dg-test", "total_amount": "10.00"})
    with pytest.raises(HTTPException) as error:
        mp_orders.parse({**base, **changes}, product="CHECKOUT_PRO")
    assert error.value.status_code == 503


def test_verified_creation_link_survives_hydration(order, commerce, provider, security_db):
    state, calls = provider
    state.update(creation="partial", omit_url=True, post_changes={"checkout_url": CHECKOUT_URL})
    result = expect(commerce("POST", order[1], key="pro-conservar-url"))
    assert result["checkout_url"] == security_db.scalar(select(mp_attempt.c.checkout_url)) == CHECKOUT_URL
    assert [m for m, _ in calls] == ["POST", "GET"]


@pytest.mark.parametrize("changes", [
    {"status_detail": None}, {"status_detail": "expired"}, {"total_paid_amount": "1.00"},
    {"external_reference": "dg-otro"}, {"checkout_url": "https://example.org/falso"},
    {"checkout_url": CHECKOUT_URL + "2"}, {"transactions": {"chargebacks": [{}]}},
])
def test_hydration_rejects_conflicting_creation(order, commerce, provider, security_db, changes):
    state, calls = provider
    state.update(creation="partial", post_changes=changes)
    assert commerce("POST", order[1], key="pro-conflicto").status_code == 503
    assert len(posts(calls)) == 1
    assert security_db.scalar(select(mp_attempt.c.checkout_url)) is None
    assert security_db.scalar(select(Payment.estado)) == "PENDIENTE"
    assert security_db.scalar(select(func.count()).select_from(Ticket)) == 0


START = datetime(2030, 1, 1, 12, tzinfo=timezone.utc)
WINDOW = {"created_date": "2030-01-01T06:00:00-06:00", "expiration_time": "PT1794S"}


@pytest.fixture
def clock(monkeypatch):
    now = [START]
    monkeypatch.setattr(mp_orders, "utcnow", lambda: now[0])
    monkeypatch.setattr("app.shared.commerce.utcnow", lambda: now[0])
    return now


@pytest.mark.parametrize("duration", ["PT1794S", "PT29M54S", "PT0H29M54.000S"])
def test_hosted_window_boundary_does_not_change_financial_state(clock, duration):
    data = detail({"external_reference": "dg-window", "total_amount": "1750.00"})
    data.update(WINDOW, expiration_time=duration, last_updated_date=(START + timedelta(minutes=20)).isoformat())
    hosted = mp_orders.HostedOrderSnapshot.model_validate(data)
    clock[0] = START + timedelta(seconds=1794, microseconds=-1)
    assert hosted.can_open
    clock[0] += timedelta(microseconds=1)
    assert not hosted.can_open and hosted.payment_state() == "PENDIENTE"
    assert mp_orders.HostedOrderSnapshot.model_validate({**data, "status": "processed",
        "status_detail": "accredited"}).payment_state() == "DESCONOCIDO"


@pytest.mark.parametrize("times", [
    {"expiration_time": v} for v in (None, 0, "1794", "PT0S", "PT-1S", "P1M", "PT", "P1DT", "PT1X")
] + [{"created_date": v} for v in (None, "2030-01-01T12:00:00", "invalid", "2030-01-02T12:00:00Z")])
def test_bad_time_only_blocks_opening(clock, times):
    data = detail({"external_reference": "dg-window", "total_amount": "1750.00"})
    hosted = mp_orders.HostedOrderSnapshot.model_validate({**data, **WINDOW, **times})
    assert not hosted.can_open and hosted.payment_state() == "PENDIENTE"
    assert mp_orders.HostedOrderSnapshot.model_validate(data).can_open


@pytest.mark.parametrize("local_seconds,external", [(900, True), (2400, True), (2400, False)])
def test_cached_url_respects_earliest_deadline(order, commerce, security_db, provider, clock, local_seconds, external):
    state, calls = provider
    sale = security_db.scalar(select(Sale))
    sale.vence_at = START + timedelta(seconds=local_seconds)
    security_db.commit()
    if external:
        state["post_changes"] = WINDOW
    result = expect(commerce("POST", order[1], key="window-cache"))
    assert result["checkout_url"] == CHECKOUT_URL
    seconds = min(local_seconds, 1794) if external else local_seconds
    due = START + timedelta(seconds=seconds)
    assert datetime.fromisoformat(result["vence"]).replace(tzinfo=timezone.utc) == due
    clock[0] = due - timedelta(microseconds=1)
    assert expect(commerce("GET", order[1]))["checkout_url"] == CHECKOUT_URL
    clock[0] = due
    assert expect(commerce("GET", order[1]))["checkout_url"] is None
    assert expect(commerce("POST", order[1], key="window-cache"))["checkout_url"] is None
    assert calls == [("POST", "/v1/orders")]


@pytest.mark.parametrize("mode", ["expired", "invalid", "conflict"])
def test_blocked_link_still_allows_reconciliation(order, commerce, security_db, provider, clock, mode):
    state, calls = provider
    security_db.scalar(select(Sale)).vence_at = START + timedelta(hours=2)
    security_db.commit()
    state["post_changes"] = dict(WINDOW)
    if mode == "expired":
        clock[0] += timedelta(minutes=30)
    elif mode == "invalid":
        state["post_changes"]["expiration_time"] = "invalid"
    else:
        state.update(creation="partial", get_changes=dict(WINDOW, expiration_time="PT30M"))
    result = expect(commerce("POST", order[1], key="window-blocked"))
    assert result["checkout_url"] is None and result["accion"] == "CONSULTAR"
    assert security_db.scalar(select(mp_attempt.c.orden_externa)) == state["detail"]["id"]
    state["detail"].update(WINDOW)
    checkout.reconcile_attempt(security_db, result["pago_id"])
    assert expect(commerce("GET", order[1]))["checkout_url"] is None
    assert security_db.scalar(select(Payment.estado)) == "PENDIENTE"
    assert security_db.scalar(select(func.count()).select_from(Ticket)) == 0
    assert len(posts(calls)) == 1


@pytest.mark.parametrize("product", ["CHECKOUT_PRO", "CHECKOUT_API"])
@pytest.mark.parametrize("status", ["failed", "canceled"])
@pytest.mark.parametrize("total", [None, "0", "10"])
@pytest.mark.parametrize("kind", ["missing", "empty", "failed", "incomplete", "processing"])
def test_terminal_evidence_matrix(product, status, total, kind):
    payload = detail({"external_reference": "dg-matrix", "total_amount": "10"},
                     status=status, status_detail=status, total_paid_amount=total,
                     processing_mode="automatic" if product == "CHECKOUT_API" else "manual")
    if kind != "missing":
        payments = []
        if kind != "empty":
            tx = dict(id="PAY1", amount="10", status="failed", status_detail="rejected_by_issuer")
            if kind != "incomplete":
                tx["paid_amount"] = "0"
            if kind == "processing":
                tx.update(status="processing", status_detail="in_process")
            payments.append(tx)
        payload["transactions"] = {"payments": payments}
    if total is None and product == "CHECKOUT_API":
        with pytest.raises(HTTPException) as exc:
            mp_orders.parse(payload, product=product)
        assert exc.value.status_code == 503
        return
    snapshot = mp_orders.parse(payload, product=product)
    closed = total == "0" and kind in {"empty", "failed"}
    assert snapshot.closed_without_charge() is closed
    terminal = "CANCELADO" if status == "canceled" else "RECHAZADO"
    assert snapshot.payment_state() == (terminal if closed else "DESCONOCIDO")


@pytest.mark.parametrize("change", [
    {"status": "action_required", "status_detail": "waiting_retry"},
    {"status": "failed", "status_detail": "waiting_retry"},
    {"status": "canceled", "status_detail": "accredited"},
    {"status": "processing", "status_detail": "in_process"},
    {"status": "failed", "status_detail": "processing_error"},
])
def test_rejected_transaction_does_not_prove_terminal_order(change):
    data = detail({"external_reference": "dg-retry", "total_amount": "10"}, **change,
                  total_paid_amount="0", transactions={"payments": [
                      dict(id="PAY1", amount="10", status="failed", status_detail="failed", paid_amount="0")]})
    snapshot = mp_orders.parse(data, product="CHECKOUT_PRO")
    assert not snapshot.closed_without_charge()
    assert snapshot.payment_state() not in {"RECHAZADO", "CANCELADO"}
