import hashlib
import hmac
import json
import time
from datetime import timedelta
from decimal import Decimal

import httpx
import pytest
from sqlalchemy import func, select

from app.core.config import settings
from app.modules.inventory.model import Inventory
from app.modules.mobile.model import mp_event
from app.modules.payments import mercado_pago
from app.modules.payments.model import Payment, PaymentMethod
from app.modules.sales.model import Sale
from app.modules.tickets.model import Ticket
from app.shared.commerce import utcnow
from .test_mobile import commerce, expect, make_quote


@pytest.fixture
def order(commerce, security_db, monkeypatch):
    monkeypatch.setattr(settings, "mercado_pago_enabled", True)
    monkeypatch.setattr(settings, "mercado_pago_access_token", "synthetic-pro-access")
    monkeypatch.setattr(settings, "mercado_pago_webhook_secret", "synthetic-secret")
    monkeypatch.setattr(settings, "mercado_pago_collector_id", 10)
    monkeypatch.setattr(settings, "mercado_pago_application_id", 99)
    monkeypatch.setattr(settings, "mercado_pago_notification_url", "https://api.example.test/webhooks/mercado-pago")
    monkeypatch.setattr(settings, "mercado_pago_success_url", "https://app.example.test/ok")
    monkeypatch.setattr(settings, "mercado_pago_failure_url", "https://app.example.test/fail")
    monkeypatch.setattr(settings, "mercado_pago_pending_url", "https://app.example.test/pending")
    security_db.add(PaymentMethod(codigo="MERCADO_PAGO", nombre="MP"))
    security_db.commit()
    q = expect(make_quote(commerce, metodo="MERCADO_PAGO", sucursal_id=1), 201)
    oid = expect(commerce("POST", "/movil/checkout", body={"cotizacion_id": q["cotizacion_id"]},
                          key="compra-electronica"), 201)["pedido_id"]
    return oid, f"/movil/pedidos/{oid}/checkout-pro"


def order_response(body, oid="ORDTST123"):
    return dict(id=oid, external_reference=body["external_reference"], type="online",
                processing_mode="manual", country_code="MEX", currency="MXN", user_id="10",
                integration_data={"application_id":"99"}, total_amount=body["total_amount"],
                total_paid_amount="0.00", status="created", status_detail="created",
                last_updated_date=utcnow().isoformat(), checkout_url="https://www.mercadopago.com.mx/checkout/v1/redirect")


@pytest.fixture
def network(monkeypatch):
    calls, payment = [], {}
    def transport(req):
        calls.append(req)
        if req.method == "POST":
            body = json.loads(req.content)
            assert req.url.path == "/v1/orders"
            assert body["processing_mode"] == "manual" and req.headers["X-Idempotency-Key"]
            created = order_response(body, "ORDTST123" if not payment else "ORDTST456")
            amount = body["items"][0]["unit_price"]
            payment.update(created, total_paid_amount=amount, status="processed", status_detail="accredited",
                           transactions={"payments":[dict(id="PAY123", amount=amount, paid_amount=amount,
                                                          status="processed", status_detail="accredited")]})
            return httpx.Response(201, json=created)
        assert req.url.path == "/v1/orders/ORDTST123"
        return httpx.Response(200, json=payment)
    with httpx.Client(base_url="https://api.mercadopago.com", transport=httpx.MockTransport(transport)) as client:
        monkeypatch.setattr(mercado_pago, "client", client)
        yield calls, payment


def notify(client, signature=None, resource="ORDTST123"):
    ts = str(int(time.time()))
    digest = hmac.new(b"synthetic-secret", f"id:{resource.lower()};request-id:unit;ts:{ts};".encode(), hashlib.sha256)
    return client.post("/webhooks/mercado-pago?data.id=" + resource, headers={
        "x-request-id": "unit", "x-signature": signature or f"ts={ts},v1={digest.hexdigest()}"})


def test_preference_and_approval(order, commerce, security_client, security_db, network):
    oid, path = order
    assert commerce("POST", path, uid=4, key="cliente-equivocado").status_code == 404
    assert commerce("POST", path, body={"monto": 1}, key="precio-manipulado").status_code == 422
    first = expect(commerce("POST", path, key="inicio-checkout"))
    assert expect(commerce("POST", path, key="inicio-checkout")) == first
    assert expect(commerce("POST", path, key="clave-distinta")) == first
    assert commerce("GET", path, uid=4).status_code == 404
    calls, payload = network
    assert len(calls) == 1
    assert Decimal(payload["total_amount"]) == security_db.scalar(select(Sale.total))
    assert notify(security_client, "invalid").status_code == 401
    assert notify(security_client).is_success
    assert notify(security_client).is_success
    assert expect(commerce("GET", path))["estado"] == "APROBADO"
    assert security_db.scalar(select(func.count()).select_from(Ticket)) == 1
    assert security_db.scalar(select(func.count()).select_from(mp_event)) == 1
    assert security_db.get(Inventory, 1).cantidad == 18
    payload.update(status="created", last_updated_date=(utcnow()-timedelta(days=1)).isoformat())
    assert notify(security_client).is_success
    assert expect(commerce("GET", path))["estado"] == "APROBADO"
    for status, refunded, expected in [("processed", 2, "REEMBOLSO_PARCIAL"),
                                       ("refunded", 0, "REEMBOLSADO"), ("charged_back", 0, "CONTRACARGO")]:
        payload.update(status=status, status_detail="partially_refunded" if refunded else status,
                       last_updated_date=utcnow().isoformat())
        if status == "charged_back":
            payload["status_detail"] = "settled"
        payload["transactions"]["refunds"] = [dict(id="REF1",transaction_id="PAY123",amount=refunded,status="processed")]
        assert notify(security_client).is_success
        assert expect(commerce("GET", path))["estado_checkout"] == expected
        assert security_db.get(Inventory, 1).cantidad == 18


@pytest.mark.parametrize("change", [dict(currency="USD"), dict(total_amount=1), dict(total_paid_amount=1),
                         dict(user_id=20), dict(integration_data={"application_id":"another"}),
                         dict(external_reference="sin-asociacion")])
def test_mismatch(order, commerce, security_client, security_db, network, change):
    expect(commerce("POST", order[1], key="inicio-checkout"))
    network[1].update(change)
    assert notify(security_client).is_success
    assert security_db.scalar(select(Sale.estado)) == "PENDIENTE"
    assert security_db.scalar(select(mp_event.c.resultado)) in {"DATOS_DISCREPANTES","REFERENCIA_DESCONOCIDA"}


@pytest.mark.parametrize("status,expected", [("created","PENDIENTE"), ("action_required","EN_PROCESO"),
    ("processing","EN_PROCESO"), ("failed","RECHAZADO"), ("canceled","CANCELADO")])
def test_payment_states(order, commerce, security_client, security_db, network, status, expected):
    first = expect(commerce("POST", order[1], key="inicio-checkout"))
    network[1]["status"] = status
    network[1]["status_detail"] = "waiting_capture" if status == "action_required" else status
    network[1]["total_paid_amount"] = "0.00"
    network[1]["transactions"] = {"payments":[]}
    assert notify(security_client).is_success
    assert security_db.scalar(select(Payment.estado)) == expected
    if status in {"failed","canceled"}:
        assert expect(commerce("POST", order[1], key="segundo-intento"))["pago_id"] != first["pago_id"]


def test_late_approval(order, commerce, security_client, security_db, network):
    expect(commerce("POST", order[1], key="inicio-checkout"))
    sale = security_db.scalar(select(Sale))
    sale.vence_at = utcnow()-timedelta(minutes=1)
    security_db.commit()
    assert notify(security_client).is_success
    assert security_db.scalar(select(mp_event.c.resultado)) == "APROBACION_NO_APLICABLE"
    assert security_db.scalar(select(Sale.estado)) == "PENDIENTE"
    assert expect(commerce("GET", "/reportes/canales", uid=1)) == {}
    path = "/administracion/pagos/mercado-pago/"
    assert commerce("GET", path + "eventos").status_code == 403
    row = expect(commerce("GET", path + "eventos", uid=1))[0]
    review = dict(pago_externo=row["pago_externo"], version=row["version"], resolucion="Caso local resuelto")
    result = expect(commerce("PUT", path + "resolucion", uid=1, body=review))
    assert result["resuelto_por"] == 1
    assert expect(commerce("PUT", path + "resolucion", uid=1, body=review)) == result


def test_ambiguous_timeout(order, commerce, monkeypatch):
    calls = []
    def timeout(req):
        calls.append((req.method, req.headers.get("x-idempotency-key"), req.content))
        if req.method == "POST":
            raise httpx.ReadTimeout("simulado")
        return httpx.Response(200, json={"elements":[]})
    with httpx.Client(base_url="https://api.mercadopago.com", transport=httpx.MockTransport(timeout)) as c:
        monkeypatch.setattr(mercado_pago, "client", c)
        for key in ("primer-intento","segundo-intento"):
            assert commerce("POST", order[1], key=key).status_code == 503
        assert expect(commerce("GET", order[1]))["accion"] == "REVISION"
        assert expect(commerce("POST", order[1], key="primer-intento"))["accion"] == "REVISION"
    assert [call[0] for call in calls] == ["POST", "GET"]


def test_disabled_checkout_does_not_contact_provider(order, commerce, monkeypatch):
    monkeypatch.setattr(settings, "mercado_pago_enabled", False)
    monkeypatch.setattr(mercado_pago, "request", lambda *a, **kw: pytest.fail("Llamada al proveedor"))
    assert commerce("POST", order[1], key="checkout-disabled").status_code == 503


@pytest.mark.parametrize("status,body", [(400, {}), (401, {"message":"synthetic"}), (403, {}),
                                         (409, {}), (429, {}), (500, {}), (503, {}),
                                         (200, []), (201, {"status":"created"})])
def test_provider_errors_preserve_reservation(order, commerce, monkeypatch, security_db, status, body):
    def respond(request):
        return httpx.Response(status, json=body)
    with httpx.Client(base_url="https://api.mercadopago.com", transport=httpx.MockTransport(respond)) as client:
        monkeypatch.setattr(mercado_pago, "client", client)
        response = commerce("POST", order[1], key="provider-error")
    assert response.status_code == 503
    assert "synthetic" not in response.text
    assert security_db.scalar(select(Payment.estado)) == "PENDIENTE"
    assert security_db.scalar(select(func.count()).select_from(Ticket)) == 0


def test_enabled_checkout_requires_complete_configuration(monkeypatch):
    from pydantic import ValidationError
    from app.core.config import Settings
    monkeypatch.delenv("MERCADO_PAGO_ACCESS_TOKEN", raising=False)
    with pytest.raises(ValidationError):
        Settings(_env_file=None, mercado_pago_enabled=True, mercado_pago_access_token=None)


def test_recover_lost_response(order, commerce, monkeypatch):
    stored = {}
    def transport(req):
        if not stored:
            assert req.method == "POST"
            stored.update(order_response(json.loads(req.content)))
            raise httpx.ReadTimeout("simulado")
        assert req.method == "GET"
        if req.url.path == "/v1/orders":
            return httpx.Response(200, json={"data":[stored], "paging":{"total":1}})
        assert req.url.path == "/v1/orders/" + stored["id"]
        return httpx.Response(200, json=stored)
    with httpx.Client(base_url="https://api.mercadopago.com", transport=httpx.MockTransport(transport)) as c:
        monkeypatch.setattr(mercado_pago, "client", c)
        assert commerce("POST", order[1], key="misma-clave").status_code == 503
        recovered = expect(commerce("POST", order[1], key="misma-clave"))
        assert recovered["checkout_url"] == stored["checkout_url"]


def test_recover_known_order_without_recreating(order, commerce, monkeypatch):
    stored = {}
    calls = []
    def transport(req):
        calls.append(req.method)
        if req.method == "POST":
            stored.update(order_response(json.loads(req.content)))
            return httpx.Response(201, json={**stored, "checkout_url": None})
        assert req.url.path == "/v1/orders/" + stored["id"]
        return httpx.Response(200, json=stored)
    with httpx.Client(base_url="https://api.mercadopago.com", transport=httpx.MockTransport(transport)) as client:
        monkeypatch.setattr(mercado_pago, "client", client)
        # Sin checkout_url en la creación, se lee la order detallada en la misma solicitud.
        result = expect(commerce("POST", order[1], key="recover-known"))
        assert result["accion"] == "ABRIR_CHECKOUT"
        assert result["checkout_url"] == stored["checkout_url"]
        assert expect(commerce("POST", order[1], key="recover-known")) == result
    assert calls == ["POST", "GET"]


@pytest.mark.parametrize("url", [
    None, "https://[", "http://www.mercadopago.com.mx/checkout",
    "https://www.mercadopago.com.mx.attacker.invalid/checkout",
    "https://user@www.mercadopago.com.mx/checkout",
    "https://www.mercadopago.com.mx:8443/checkout",
    "https://www.mercado\npago.com.mx/checkout",
])
def test_unusable_checkout_url(url):
    from fastapi import HTTPException
    with pytest.raises(HTTPException) as failure:
        mercado_pago.checkout_link(url)
    assert failure.value.status_code == 503


def test_independent_purchase_amounts(commerce, security_db, monkeypatch):
    from app.modules.products.model import Product
    monkeypatch.setattr(settings, "mercado_pago_enabled", True)
    monkeypatch.setattr(settings, "mercado_pago_access_token", "synthetic-pro-access")
    monkeypatch.setattr(settings, "mercado_pago_webhook_secret", "synthetic-secret")
    monkeypatch.setattr(settings, "mercado_pago_collector_id", 10)
    monkeypatch.setattr(settings, "mercado_pago_application_id", 99)
    monkeypatch.setattr(settings, "mercado_pago_notification_url", "https://api.example.test/webhooks/mercado-pago")
    monkeypatch.setattr(settings, "mercado_pago_success_url", "https://app.example.test/ok")
    monkeypatch.setattr(settings, "mercado_pago_failure_url", "https://app.example.test/fail")
    monkeypatch.setattr(settings, "mercado_pago_pending_url", "https://app.example.test/pending")
    security_db.add(PaymentMethod(codigo="MERCADO_PAGO", nombre="MP"))
    previous = []
    identities = set()
    def create(method, path, *, json, idempotency_key, profile=None):
        assert method == "POST" and path == "/v1/orders"
        identity = (idempotency_key, json["external_reference"])
        assert all(identity[0] != k and identity[1] != ref for k, ref in identities)
        identities.add(identity)
        result = order_response(json, f"ORDTST{len(identities)}")
        result["checkout_url"] += "?order_id=" + result["id"]
        return result
    monkeypatch.setattr(mercado_pago, "request", create)
    for amount in (409, 63, 126):
        security_db.get(Product, 1).precio = Decimal(amount) / 2
        security_db.commit()
        quote = expect(make_quote(commerce, metodo="MERCADO_PAGO", sucursal_id=1), 201)
        oid = expect(commerce("POST", "/movil/checkout", key=f"purchase-{amount}",
                              body={"cotizacion_id": quote["cotizacion_id"]}), 201)["pedido_id"]
        path = f"/movil/pedidos/{oid}/checkout-pro"
        info = expect(commerce("POST", path, key=f"checkout-{amount}"))
        assert security_db.get(Payment, info["pago_id"]).monto == amount
        assert expect(commerce("GET", path)) == info
        for prior in previous:
            assert commerce("GET", path + f"?pago_id={prior['pago_id']}").status_code == 404
            assert prior["checkout_url"] != info["checkout_url"]
        previous.append(info)


def test_webhook_retriable_failure(order, commerce, security_client, security_db, monkeypatch, network):
    from app.modules.payments import checkout
    expect(commerce("POST", order[1], key="inicio-checkout"))
    def fail(*args):
        raise RuntimeError("Fallo de persistencia simulado")
    with monkeypatch.context() as isolated:
        isolated.setattr(checkout, "ticket", fail)
        assert notify(security_client).status_code >= 500
    assert security_db.scalar(select(Sale.estado)) == "PENDIENTE"
    assert not security_db.scalar(select(func.count()).select_from(mp_event))
    assert notify(security_client).is_success


def test_signature_expired(order, security_client, network):
    ts = str(int(time.time()) - 3600)
    digest = hmac.new(b"synthetic-secret", f"id:ordtst123;request-id:unit;ts:{ts};".encode(), hashlib.sha256)
    assert notify(security_client, f"ts={ts},v1={digest.hexdigest()}").status_code == 401
    assert not network[0]


@pytest.mark.parametrize("historical", [True, False])
def test_numeric_webhook_isolates_historical_attempts(order, commerce, security_client, security_db,
                                                       network, monkeypatch, historical):
    from sqlalchemy import update
    from app.modules.mobile.model import mp_attempt
    first = expect(commerce("POST", order[1], key="inicio-checkout"))
    if historical:
        security_db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == first["pago_id"]).values(
            orden_externa=None, clave_orden=None, solicitud_orden=None, preferencia="historical-pref"))
        security_db.commit()
    response = dict(id=987, status="approved", date_last_updated=utcnow().isoformat(),
                    collector_id=10, currency_id="MXN", transaction_amount=network[1]["total_amount"],
                    external_reference=network[1]["external_reference"])
    def get(method, path, **kwargs):
        assert (method, path) == ("GET","/v1/payments/987")
        return response
    monkeypatch.setattr(mercado_pago, "request", get)
    assert notify(security_client, resource="987").is_success
    assert security_db.scalar(select(Sale.estado)) == ("CONFIRMADA" if historical else "PENDIENTE")


def test_transaction_not_accredited(order, commerce, security_client, security_db, network):
    expect(commerce("POST", order[1], key="inicio-checkout"))
    network[1]["transactions"]["payments"][0]["status"] = "processing"
    assert notify(security_client).is_success
    assert security_db.scalar(select(mp_event.c.resultado)) == "DATOS_DISCREPANTES"
    assert not security_db.scalar(select(func.count()).select_from(Ticket))


def test_open_chargeback_requires_reconciliation(order, commerce, security_client, security_db, network):
    expect(commerce("POST", order[1], key="inicio-checkout"))
    assert notify(security_client).is_success
    network[1].update(status="charged_back", status_detail="in_process", last_updated_date=utcnow().isoformat())
    assert notify(security_client).is_success
    result = expect(commerce("GET", order[1]))
    assert result["estado_checkout"] == "EN_DISPUTA" and result["estado"] == "EN_PROCESO"
    assert security_db.get(Inventory, 1).cantidad == 18
    network[1].update(status_detail="reimbursed", last_updated_date=utcnow().isoformat())
    assert notify(security_client).is_success
    result = expect(commerce("GET", order[1]))
    assert result["estado_checkout"] == "CONTRACARGO_REINTEGRADO" and result["estado"] == "EN_PROCESO"
    assert security_db.scalar(select(mp_event.c.resultado).where(
        mp_event.c.estado == "CONTRACARGO_REINTEGRADO")) == "REVISION_FINANCIERA"
    assert security_db.scalar(select(func.count()).select_from(Ticket)) == 1
    assert security_db.get(Inventory, 1).cantidad == 18


def test_checkout_pro_order_sends_payer_email(order, commerce, network):
    """Regresión: Checkout Pro vía Orders exige payer.email en la order (documentación oficial)."""
    oid, path = order
    first = expect(commerce("POST", path, key="pagador-checkout-pro"))
    calls, _ = network
    body = json.loads(calls[0].content)
    assert body["payer"] == {"email": "user3@example.com"}
    assert body["type"] == "online" and body["processing_mode"] == "manual"
    assert "transactions" not in body, "Checkout Pro no envía datos de tarjeta: los captura Mercado Pago"
    assert first["checkout_url"].startswith("https://www.mercadopago.com.mx/")


def test_checkout_pro_without_customer_email_is_rejected_before_provider(order, commerce, security_db, network):
    from app.modules.users.model import User
    oid, path = order
    customer = security_db.get(User, 3)
    customer.username, customer.email = "cliente-sin-correo", None
    security_db.commit()
    response = commerce("POST", path, key="sin-correo")
    assert response.status_code == 409 and response.json()["detail"] == "Se requiere correo del cliente"
    calls, _ = network
    assert calls == []
    assert security_db.scalar(select(func.count()).select_from(Payment)) == 0


@pytest.mark.parametrize("outcome", ["failed", "processing", "conflict", "unavailable", "review"])
def test_scheduled_expiration(order, commerce, security_client, security_db, network, outcome):
    from scripts.expire_mobile_reservations import _sweep
    from app.modules.orders.model import Order

    oid, path = order
    expect(commerce("POST", path, key="expiration-attempt"))
    calls, snapshot = network
    approval = snapshot.copy()
    snapshot.update(status="failed", status_detail="failed", total_paid_amount="0.00", transactions={"payments": []})
    if outcome == "processing":
        snapshot.update(status="processing", status_detail="processing")
    if outcome == "conflict":
        snapshot["transactions"] = approval["transactions"]
    if outcome == "unavailable":
        snapshot.pop("user_id")
    if outcome == "review":
        snapshot["currency"] = "USD"
    if outcome == "failed":
        assert notify(security_client).is_success
        assert _sweep(security_db, 0, 1)["revisadas"] == 0
    sale = security_db.scalar(select(Sale))
    sale.vence_at = utcnow() - timedelta(minutes=1)
    security_db.commit()
    reserved = security_db.get(Inventory, 1).cantidad
    assert _sweep(security_db, sale.id, 1)["revisadas"] == 0
    first = _sweep(security_db, 0, 1)
    assert _sweep(security_db, 0, 1)["canceladas"] == 0
    security_db.expire_all()
    assert sum(req.method == "POST" for req in calls) == 1
    if outcome == "failed":
        assert first["canceladas"] == 1
        assert sale.estado == "CANCELADA"
        assert security_db.get(Order, oid).estado == "CANCELADO"
        assert security_db.get(Inventory, 1).cantidad == 20
        snapshot.update(approval, last_updated_date=utcnow().isoformat())
        for _ in range(2):
            assert notify(security_client).is_success
        security_db.expire_all()
        assert sale.estado == "CANCELADA"
        assert security_db.get(Inventory, 1).cantidad == 20
        assert security_db.scalar(select(func.count()).select_from(mp_event).where(
            mp_event.c.resultado == "APROBACION_NO_APLICABLE")) == 1
        assert expect(commerce("GET", "/reportes/canales", uid=1)) == {}
        assert expect(commerce("GET", "/reportes/pagos?solo_confirmados=true", uid=1)) == []
    else:
        assert first["diferidas"] == 1
        assert sale.estado == security_db.get(Order, oid).estado == "PENDIENTE"
        assert security_db.get(Inventory, 1).cantidad == reserved
    assert security_db.scalar(select(func.count()).select_from(Ticket)) == 0


@pytest.mark.parametrize("env,mp,target,allowed", [
    ("production", "production", "direct", False),
    ("production", "test", "direct", False),
    ("staging", "production", "direct", False),
    ("development", "test", "direct", False),
    ("staging", "test", "wrong", False),
    ("staging", "test", "override", False),
    ("staging", "test", "direct", True),
    ("staging", "test", "pooler", True),
])
def test_scheduled_cli_isolation(monkeypatch, env, mp, target, allowed):
    from unittest.mock import Mock
    from scripts import expire_mobile_reservations as job

    project = "a" * 20
    direct = f"postgresql+psycopg://db.{project}.supabase.co/postgres"
    urls = dict(direct=direct, wrong=direct.replace(project, "b" * 20),
                override=direct + "?host=other.example",
                pooler=f"postgresql+psycopg://postgres.{project}@aws-0-test.pooler.supabase.com/postgres")
    monkeypatch.setenv("EXPIRATION_STAGING_PROJECT_REF", project)
    monkeypatch.setattr(settings, "app_env", env)
    monkeypatch.setattr(settings, "mercado_pago_environment", mp)
    monkeypatch.setattr(settings, "database_url", urls[target])
    monkeypatch.setattr("sys.argv", ["job", "--scheduled-after-id", "10", "--limit", "25"])
    session = Mock(side_effect=RuntimeError("verified"))
    monkeypatch.setattr(job, "SessionLocal", session)
    if allowed:
        with pytest.raises(RuntimeError, match="verified"):
            job.main()
        session.assert_called_once()
    else:
        with pytest.raises(SystemExit) as exc:
            job.main()
        assert exc.value.code == 2
        session.assert_not_called()


def test_staging_expiration_refuses_unknown_seller(order, commerce, security_db, network, monkeypatch):
    from app.modules.payments.checkout import reconcile_attempt
    from fastapi import HTTPException

    pid = expect(commerce("POST", order[1], key="expiration-seller"))["pago_id"]
    monkeypatch.setattr(settings, "app_env", "staging")
    monkeypatch.setattr(settings, "mercado_pago_environment", "test")
    with pytest.raises(HTTPException, match="Sandbox"):
        reconcile_attempt(security_db, pid, close_expired=True)
    assert len(network[0]) == 1


@pytest.mark.parametrize("case", ["clean", "no_total", "no_transactions", "paid", "authorization",
                                  "refund", "chargeback", "different_id", "stale", "retry"])
def test_remote_cancel_requires_inactive_order(order, commerce, network, security_db, monkeypatch, case):
    from app.modules.sales.service import expire_sales

    expect(commerce("POST", order[1], key="cancel-expired-pro"))
    sale = security_db.scalar(select(Sale))
    sale.vence_at = utcnow() - timedelta(minutes=1)
    security_db.commit()
    snapshot = dict(network[1], status="created", status_detail="created", total_paid_amount="0",
                    transactions={"payments": []})
    if case == "no_total":
        snapshot.pop("total_paid_amount")
    if case == "no_transactions":
        snapshot.pop("transactions")
    if case == "paid":
        snapshot["total_paid_amount"] = "1"
    if case == "authorization":
        snapshot["transactions"]["payments"] = [dict(id="PAY1", amount=snapshot["total_amount"],
            status="action_required", status_detail="waiting_capture", paid_amount="0")]
    if case == "refund":
        snapshot["transactions"]["refunds"] = [dict(id="REF1", transaction_id="PAY1", amount="1", status="processed")]
    if case == "chargeback":
        snapshot["transactions"]["chargebacks"] = [{"status": "in_process"}]
    if case == "retry":
        snapshot.update(status="action_required", status_detail="waiting_retry")
    calls = []

    def lookup(method, path, **kwargs):
        calls.append((method, path))
        if method == "POST":
            assert path == "/v1/orders/ORDTST123/cancel" and kwargs["idempotency_key"]
            return {}
        assert path == "/v1/orders/ORDTST123"
        if len(calls) == 1:
            return snapshot
        return dict(snapshot, status="canceled", status_detail="expired",
                    id="ORDOTHER" if case == "different_id" else snapshot["id"],
                    last_updated_date=(utcnow() - timedelta(days=1) if case == "stale" else utcnow()).isoformat())

    monkeypatch.setattr(mercado_pago, "request", lookup)
    result = expire_sales(security_db, None)
    expected = ["GET", "POST", "GET"] if case in {"clean", "different_id", "stale"} else ["GET"]
    assert [method for method, _ in calls] == expected
    if case == "stale":
        assert expire_sales(security_db, None)["ventas_canceladas"] == []
        assert [method for method, _ in calls] == [*expected, "GET"]
    assert result["ventas_canceladas"] == ([sale.id] if case == "clean" else [])
    assert security_db.get(Inventory, 1).cantidad == (20 if case == "clean" else 18)


def test_manual_and_admin_paths_preserve_uncertain_payment(order, commerce, network, security_db):
    expect(commerce("POST", order[1], key="manual-open-order"))
    sale = security_db.scalar(select(Sale))
    for uid in (1, 2):
        assert commerce("POST", f"/ventas/{sale.id}/cancelar", uid=uid,
                        body={"motivo": "Solicitud manual"}).status_code == 409
    assert commerce("POST", f"/mis-pedidos/{order[0]}/cancelar").status_code == 409
    sale.vence_at = utcnow() - timedelta(minutes=1)
    security_db.commit()
    network[1].update(status="action_required", status_detail="waiting_retry", total_paid_amount="0",
                      transactions={"payments": []})
    assert expect(commerce("POST", "/ventas/expirar?limit=25", uid=1)) == {"ventas_canceladas": []}
    assert security_db.get(Inventory, 1).cantidad == 18
    assert security_db.scalar(select(Payment.estado)) == "PENDIENTE"


@pytest.mark.parametrize("case", ["same_version_other_payment", "newer_event"])
def test_replayed_closure_cannot_override_new_evidence(order, commerce, network, security_client, security_db, case):
    from app.modules.sales.service import expire_sales

    expect(commerce("POST", order[1], key="replay-expiration"))
    snapshot = network[1]
    snapshot.update(status="failed", status_detail="rejected_by_issuer", total_paid_amount="0")
    payment = snapshot["transactions"]["payments"][0]
    payment.update(status="failed", status_detail="rejected_by_issuer", paid_amount="0")
    assert notify(security_client).is_success
    assert security_db.scalar(select(Payment.estado)) == "RECHAZADO"
    if case == "same_version_other_payment":
        payment["id"] = "PAYOTHER"
    else:
        terminal = snapshot.copy()
        snapshot.update(status="action_required", status_detail="waiting_retry",
                        last_updated_date=(utcnow() + timedelta(seconds=2)).isoformat())
        assert notify(security_client).is_success
        snapshot.update(terminal)
    sale = security_db.scalar(select(Sale))
    sale.vence_at = utcnow() - timedelta(minutes=1)
    security_db.commit()
    assert expire_sales(security_db, None) == {"ventas_canceladas": []}
    assert security_db.get(Inventory, 1).cantidad == 18


def test_verified_historical_preference_can_reconcile_in_staging(order, commerce, network, monkeypatch, security_db):
    from sqlalchemy import update
    from app.core import sandbox_identity
    from app.modules.mobile.model import mp_attempt
    from app.modules.payments.checkout import reconcile_attempt

    pid = expect(commerce("POST", order[1], key="legacy-identity"))["pago_id"]
    security_db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == pid).values(
        orden_externa=None, clave_orden=None, solicitud_orden=None, preferencia="legacy-pref"))
    security_db.get(Payment, pid).proveedor_payment_id = "987"
    security_db.commit()
    seller, app_id = next(iter(sandbox_identity.AUTHORIZED["CHECKOUT_PRO"]))
    monkeypatch.setattr(settings, "app_env", "staging")
    monkeypatch.setattr(settings, "mercado_pago_environment", "test")
    monkeypatch.setattr(settings, "mercado_pago_collector_id", seller)
    monkeypatch.setattr(settings, "mercado_pago_application_id", app_id)
    monkeypatch.setattr(sandbox_identity, "_verified", {})
    monkeypatch.setattr(sandbox_identity, "account_owner", lambda profile: seller)

    def lookup(method, path, **kwargs):
        assert (method, path) == ("GET", "/v1/payments/987")
        return dict(id=987, status="approved", date_last_updated=utcnow().isoformat(),
                    collector_id=seller, currency_id="MXN", transaction_amount=network[1]["total_amount"],
                    external_reference=network[1]["external_reference"])

    monkeypatch.setattr(mercado_pago, "request", lookup)
    assert reconcile_attempt(security_db, pid, close_expired=True) is None
    assert security_db.scalar(select(Sale.estado)) == "CONFIRMADA"
    assert security_db.scalar(select(func.count()).select_from(Ticket)) == 1


def test_approval_during_created_lookup_prevents_cancel(order, commerce, network, security_db, monkeypatch):
    from app.modules.payments.checkout import apply_payment
    from app.modules.sales.service import expire_sales

    expect(commerce("POST", order[1], key="cancel-approval-race"))
    sale = security_db.scalar(select(Sale))
    sale.vence_at = security_db.scalar(select(Payment)).fecha_vencimiento = utcnow() - timedelta(minutes=1)
    security_db.commit()
    approval = network[1]
    created = dict(approval, status="created", status_detail="created", total_paid_amount="0",
                   last_updated_date=(utcnow() - timedelta(minutes=2)).isoformat(), transactions={"payments": []})

    def lookup(method, path, **kwargs):
        assert method == "GET"
        apply_payment(security_db, approval["id"], approval, profile=kwargs["profile"])
        return created

    monkeypatch.setattr(mercado_pago, "request", lookup)
    assert expire_sales(security_db, None) == {"ventas_canceladas": []}
    assert security_db.scalar(select(Sale.estado)) == "CONFIRMADA"
    assert security_db.scalar(select(func.count()).select_from(Ticket)) == 1
    assert security_db.get(Inventory, 1).cantidad == 18
