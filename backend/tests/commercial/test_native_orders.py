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
    gets = []
    def provider(method, path, **kwargs):
        calls.append(method)
        if method == "GET":
            gets.append(path)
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
    # Mercado Pago sends data.id=ORDTST123 but signs the alphanumeric id in lowercase.
    manifest = f"id:ordtst123;request-id:test;ts:{ts};".encode()
    upper = f"id:ORDTST123;request-id:test;ts:{ts};".encode()
    hook = "/webhooks/mercado-pago/checkout-api?data.id=ORDTST123"
    tampered = "/webhooks/mercado-pago/checkout-api?data.id=ORDTST124"
    key = b"native-synthetic-key"
    for url, secret, signed, expected in [
            (hook, b"synthetic-secret", manifest, 401),  # wrong secret
            (hook, key, upper, 401),                     # manifest signed with the raw uppercase id
            (tampered, key, manifest, 401),              # valid signature, manipulated id
            (hook, key, manifest, 200),                  # authentic notification
            (hook, key, manifest, 200)]:                 # duplicate delivery
        digest = hmac.new(secret,signed,hashlib.sha256).hexdigest()
        assert security_client.post(url,headers={"x-request-id":"test","x-signature":f"ts={ts},v1={digest}"}).status_code == expected
    assert calls == ["POST","GET","GET"]
    # The order is queried with the original identifier, never the lowercase manifest form.
    assert gets == ["/v1/orders/ORDTST123", "/v1/orders/ORDTST123"]
    assert commerce("GET",path+"/"+str(result["pago_id"])).json()["estado"] == "APROBADO"
    assert security_db.scalar(select(func.count()).select_from(Ticket)) == 1


def test_resolution_http_and_late_request(order, commerce, security_client, headers, monkeypatch):
    from fastapi import HTTPException

    calls = []

    def lost(method, path, **kwargs):
        calls.append(path)
        raise HTTPException(503)

    monkeypatch.setattr(mercado_pago, "request", lost)
    oid, _ = order
    path = f"/movil/pedidos/{oid}/pagos-nativos"
    resolve = path + "/resolucion"
    ctx = commerce("GET", "/movil/pagos/contexto").json()["contexto"]
    key = str(uuid4())
    h = {**headers(3), "X-Financial-Context": ctx, "Idempotency-Key": key}
    assert security_client.post(resolve).status_code in {401, 403}
    assert commerce("POST", resolve, key=key).status_code == 422
    assert security_client.post(resolve, headers={**h, **headers(2)}).status_code == 403
    assert commerce("GET", path + "/recuperacion", key=key).status_code == 404
    for attr, changed in [("mp_native_application_id", 111), ("mp_native_collector_id", 222),
                          ("mercado_pago_environment", "production"), ("mercado_pago_native_qa_restricted", True)]:
        with monkeypatch.context() as m:
            m.setattr(settings, attr, changed)
            assert security_client.post(resolve, headers=h).status_code in {409, 503}
    result = security_client.post(resolve, headers=h)
    assert result.status_code == 200, result.text
    assert result.json()["clave"] == key and result.json()["pedido_id"] == oid
    assert result.json()["estado"] == "CERRADA_SIN_ENVIO"
    assert security_client.post(resolve, headers=h).json() == result.json()
    body = {"token": "syntheticNewConsentToken", "marca": "visa", "tipo": "credit_card"}
    assert commerce("POST", path, key=key, body=body).status_code == 409
    assert calls == []
    new = {**h, "Idempotency-Key": str(uuid4())}
    assert security_client.post(path, headers=new, json=body).json()["accion"] == "REVISION"
    assert security_client.post(resolve, headers=new).status_code == 409
    assert security_client.post(resolve, headers=h).status_code == 409
    assert commerce("POST", path, key=str(uuid4()), body=body).status_code == 409
    assert calls == ["/v1/orders"]


def test_rejection_requires_new_key_and_token(order, commerce, monkeypatch):
    calls = []

    def rejected(method, path, *, json, **kwargs):
        calls.append(path)
        return {**native_order_response(json), "processing_mode": "automatic", "id": f"ORDTEST{len(calls)}",
                "status": "failed", "status_detail": "failed"}

    monkeypatch.setattr(mercado_pago, "request", rejected)
    path = f"/movil/pedidos/{order[0]}/pagos-nativos"
    key = str(uuid4())
    body = {"marca": "visa", "tipo": "credit_card", "token": "syntheticRejectedToken"}
    assert commerce("POST", path, key=key, body=body).json()["puede_reintentar"]
    assert commerce("GET", path + "/recuperacion", key=key).json()["estado"] == "RECHAZADO"
    assert commerce("POST", path, key=str(uuid4()), body=body).status_code == 409
    body["token"] = "syntheticSecondToken"
    assert commerce("POST", path, key=key, body=body).json()["estado"] == "RECHAZADO"
    assert len(calls) == 1
    assert commerce("POST", path, key=str(uuid4()), body=body).json()["estado"] == "RECHAZADO"
    assert len(calls) == 2
