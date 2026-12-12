from uuid import uuid4
import hashlib
import hmac
import time

import pytest
from sqlalchemy import func, select

from app.main import app
from app.core.config import settings
from app.modules.mobile.model import mp_attempt
from app.modules.payments import mercado_pago
from app.modules.payments.native_routes import native_enabled
from app.modules.tickets.model import Ticket
from .test_checkout_pro import order, order_response
from .test_mobile import commerce


@pytest.fixture(autouse=True)
def native_profile_fixture(monkeypatch):
    from pydantic import SecretStr
    monkeypatch.setattr(settings, "mercado_pago_environment", "test")
    monkeypatch.setattr(settings, "mercado_pago_homologacion", True)
    monkeypatch.setattr(settings, "mercado_pago_native_payments_enabled", True)
    monkeypatch.setattr(settings, "mp_native_public_key", "TEST-native-pk")
    monkeypatch.setattr(settings, "mp_native_access_token", SecretStr("TEST-native-access"))
    monkeypatch.setattr(settings, "mp_native_collector_id", 777)
    monkeypatch.setattr(settings, "mp_native_application_id", 999)
    monkeypatch.setattr(settings, "mp_native_webhook_secret", SecretStr("native-synthetic-key"))


def native_order_response(body):
    res = order_response(body)
    res["user_id"] = settings.mp_native_collector_id
    res["integration_data"] = {"application_id": str(settings.mp_native_application_id)}
    return res


@pytest.mark.parametrize("lost", [False, True])
def test_native_attempt_keeps_single_charge(order, commerce, security_db, monkeypatch, lost):
    oid, hosted = order
    monkeypatch.setitem(app.dependency_overrides, native_enabled, lambda: None)
    requests = []
    token = "syntheticUniqueCardToken123"
    def request(method, path, *, json, idempotency_key, profile=None):
        from fastapi import HTTPException
        requests.append(path)
        assert method == "POST" and path == "/v1/orders"
        assert profile is not None and profile.product == "CHECKOUT_API"
        assert json["transactions"]["payments"][0]["payment_method"]["token"] == token
        if lost:
            raise HTTPException(503)
        result = native_order_response(json)
        amount = json["total_amount"]
        result.update(processing_mode="automatic", total_paid_amount=amount, status="processed",
                      status_detail="accredited", transactions={"payments": [{
                          "id": "PAY123", "amount": amount, "paid_amount": amount,
                          "status": "processed", "status_detail": "accredited"}]})
        return result
    monkeypatch.setattr(mercado_pago, "request", request)
    path = f"/movil/pedidos/{oid}/pagos-nativos"
    key = str(uuid4())
    body = {"token": token, "marca": "visa", "tipo": "credit_card"}
    assert commerce("GET", path + "/recuperacion", key=key).status_code == 404
    first = commerce("POST", path, body=body, key=key)
    assert first.status_code == 200, first.text
    assert first.json()["accion"] == ("REVISION" if lost else "FINALIZAR")
    assert commerce("POST", path, body=body, key=key).json() == first.json()
    recovered = commerce("GET", path + "/recuperacion", key=key).json()
    assert recovered.pop("operacion_incierta") is lost
    assert recovered.pop("estado_intento") == ("CONCILIACION" if lost else "APROBADO")
    assert recovered == first.json()
    assert commerce("GET", path + "/recuperacion", key=str(uuid4())).status_code == 409
    with monkeypatch.context() as changed:
        changed.setattr(settings, "mp_native_collector_id", 800)
        assert commerce("GET", path + "/recuperacion", key=key).status_code == 404
    with monkeypatch.context() as changed:
        changed.setattr(settings, "mercado_pago_environment", "production")
        assert commerce("GET", path + "/recuperacion", key=key).status_code == 404
    assert commerce("GET", path + "/recuperacion", uid=2, key=key).status_code in {403, 404}
    assert commerce("POST", hosted, key="hosted-after-native").status_code == 409
    assert commerce("GET", hosted).status_code == 404
    assert requests == ["/v1/orders"]
    journal = security_db.scalar(select(mp_attempt.c.solicitud_orden))
    assert set(journal) == {"total_amount", "contexto"}
    assert journal["contexto"] == settings.financial_context
    assert security_db.scalar(select(func.count()).select_from(Ticket)) == int(not lost)


def test_financial_validation_does_not_echo_input(order, commerce, monkeypatch):
    monkeypatch.setitem(app.dependency_overrides, native_enabled, lambda: None)
    marker = "synthetic-sensitive-field"
    response = commerce("POST", f"/movil/pedidos/{order[0]}/pagos-nativos",
                        body={marker: marker}, key=str(uuid4()))
    assert response.status_code == 422
    assert marker not in response.text


@pytest.mark.parametrize("status,detail,expected,action", [
    ("failed","failed","RECHAZADO","FINALIZAR"),
    ("canceled","canceled","CANCELADO","FINALIZAR"),
    ("processing","processing","EN_PROCESO","CONSULTAR"),
    ("action_required","pending_challenge","PENDIENTE","REVISION"),
])
def test_native_outcomes(order, commerce, monkeypatch, caplog, status, detail, expected, action):
    monkeypatch.setitem(app.dependency_overrides, native_enabled, lambda: None)
    def provider(method, path, *, json, idempotency_key, profile=None):
        return {**native_order_response(json), "processing_mode":"automatic","status":status,"status_detail":detail}
    monkeypatch.setattr(mercado_pago,"request",provider)
    token = "syntheticSensitiveTokenForLogs"
    result = commerce("POST",f"/movil/pedidos/{order[0]}/pagos-nativos",key=str(uuid4()),
                      body={"marca":"visa","tipo":"credit_card","token":token})
    assert result.status_code == 200
    assert result.json()["estado"] == expected and result.json()["accion"] == action
    assert result.json()["puede_reintentar"] == (status in {"failed","canceled"})
    assert token not in caplog.text and token not in result.text


def test_signed_native_webhook_recovers_unidentified_order(order, commerce, security_db, security_client, monkeypatch):
    from fastapi import HTTPException
    path = f"/movil/pedidos/{order[0]}/pagos-nativos"
    monkeypatch.setitem(app.dependency_overrides,native_enabled,lambda: None)
    snapshot = {}
    calls = []
    def provider(method, path, **kwargs):
        calls.append(method)
        if method == "POST":
            snapshot.update(native_order_response(kwargs["json"]))
            total = snapshot["total_amount"]
            snapshot.update(processing_mode="automatic",status="processed",status_detail="accredited",total_paid_amount=total,
                            transactions={"payments":[dict(id="PAY001",amount=total,paid_amount=total,
                                                           status="processed",status_detail="accredited")]})
            raise HTTPException(503)
        return snapshot
    monkeypatch.setattr(mercado_pago,"request",provider)
    result = commerce("POST",path,key=str(uuid4()),body={
        "token":"syntheticUnknownOrderToken","marca":"visa","tipo":"credit_card"}).json()
    assert result["accion"] == "REVISION"
    ts = str(int(time.time()))
    manifest = f"id:ORDTST123;request-id:test;ts:{ts};".encode()
    hook = "/webhooks/mercado-pago/checkout-api?data.id=ORDTST123"
    for secret, expected in [(b"synthetic-secret",401),(b"native-synthetic-key",200),(b"native-synthetic-key",200)]:
        digest = hmac.new(secret,manifest,hashlib.sha256).hexdigest()
        assert security_client.post(hook,headers={"x-request-id":"test","x-signature":f"ts={ts},v1={digest}"}).status_code == expected
    assert calls == ["POST","GET","GET"]
    assert commerce("GET",path+"/"+str(result["pago_id"])).json()["estado"] == "APROBADO"
    assert security_db.scalar(select(func.count()).select_from(Ticket)) == 1
