"""Pruebas de endurecimiento de seguridad V3.6.2 (ALTO-1, ALTO-2, MEDIO-1, MEDIO-2)."""
from concurrent.futures import ThreadPoolExecutor
import hashlib
import hmac
import time

import httpx
import pytest
from fastapi import HTTPException
from pydantic import SecretStr, ValidationError

from app.core.config import Settings, settings
from app.core.payment_profiles import PaymentProfileRegistry
from app.modules.mobile.service import method_available
from app.modules.payments import mercado_pago


def _base_env(**overrides):
    data = {
        "app_env": "test",
        "database_url": "postgresql+psycopg://test:test@127.0.0.1:1/disabled",
        "jwt_secret_key": "test-only-key-not-for-deployment-0123456789abcdef",
        "mercado_pago_environment": "test",
    }
    data.update(overrides)
    return data


def test_alto1_alto2_no_secret_leak_in_dump_json_or_validation_errors():
    legacy_tok = "LEGACY_TOP_SECRET_TOKEN_999"
    legacy_wh = "LEGACY_TOP_SECRET_WEBHOOK_999"
    native_tok = "NATIVE_TOP_SECRET_TOKEN_999"
    native_wh = "NATIVE_TOP_SECRET_WEBHOOK_999"

    cfg = Settings(**_base_env(
        mercado_pago_access_token=legacy_tok,
        mercado_pago_webhook_secret=legacy_wh,
        mercado_pago_native_webhook_secret="LEGACY_NAT_WH_999",
        mp_native_access_token=native_tok,
        mp_native_public_key="TEST-PK-PUBLIC",
        mp_native_application_id=9002,
        mp_native_collector_id=555,
        mp_native_webhook_secret=native_wh,
    ))
    serialized = str(cfg.model_dump()) + cfg.model_dump_json() + repr(cfg) + str(cfg)
    for secret in (legacy_tok, legacy_wh, "LEGACY_NAT_WH_999", native_tok, native_wh):
        assert secret not in serialized

    shared_secret = "SHARED_FORBIDDEN_SECRET_XYZ"
    with pytest.raises(ValidationError) as exc_info:
        Settings(**_base_env(
            mp_pro_access_token="PRO_ERR_TOK_XYZ",
            mp_pro_application_id=1001,
            mp_pro_collector_id=555,
            mp_pro_webhook_secret=shared_secret,
            mp_native_access_token="NAT_ERR_TOK_XYZ",
            mp_native_public_key="TEST-PK",
            mp_native_application_id=2002,
            mp_native_collector_id=555,
            mp_native_webhook_secret=shared_secret,
        ))
    exc = exc_info.value
    all_error_views = str(exc) + repr(exc) + str(exc.errors()) + exc.json()
    for secret in ("PRO_ERR_TOK_XYZ", "NAT_ERR_TOK_XYZ", shared_secret):
        assert secret not in all_error_views


def test_medio1_mobile_method_available_enforces_qa_allowlist(monkeypatch):
    monkeypatch.setattr(settings, "mercado_pago_environment", "test")
    monkeypatch.setattr(settings, "mercado_pago_homologacion", True)
    monkeypatch.setattr(settings, "mercado_pago_enabled", False)
    monkeypatch.setattr(settings, "mercado_pago_native_payments_enabled", True)
    monkeypatch.setattr(settings, "mercado_pago_native_qa_restricted", True)
    monkeypatch.setattr(settings, "mercado_pago_native_qa_allowlist", [42])
    monkeypatch.setattr(settings, "mp_native_public_key", "TEST-native-pk")
    monkeypatch.setattr(settings, "mp_native_access_token", SecretStr("TEST-native-tok"))
    monkeypatch.setattr(settings, "mp_native_collector_id", 555)
    monkeypatch.setattr(settings, "mp_native_application_id", 9002)
    monkeypatch.setattr(settings, "mp_native_webhook_secret", SecretStr("native-secret"))

    class DummyDB:
        def scalar(self, _):
            return 1

    # Usuario fuera de allowlist bloqueado cuando Pro está deshabilitado
    with pytest.raises(HTTPException) as exc:
        method_available(DummyDB(), "MERCADO_PAGO", actor_id=99)
    assert exc.value.status_code == 409

    # Usuario autorizado en allowlist permitido
    method_available(DummyDB(), "MERCADO_PAGO", actor_id=42)

    # Si Checkout Pro está habilitado, usuario fuera de allowlist conserva acceso a Pro
    monkeypatch.setattr(settings, "mercado_pago_enabled", True)
    method_available(DummyDB(), "MERCADO_PAGO", actor_id=99)


def test_medio2_concurrent_multi_application_http_token_isolation(monkeypatch):
    cfg = Settings(**_base_env(
        mp_pro_access_token="TOKEN-PRO-CONCURRENT-A",
        mp_pro_application_id=1001,
        mp_pro_collector_id=555,
        mp_pro_webhook_secret="pro-wh-secret",
        mp_native_access_token="TOKEN-NATIVE-CONCURRENT-B",
        mp_native_public_key="TEST-native-pk",
        mp_native_application_id=2002,
        mp_native_collector_id=555,
        mp_native_webhook_secret="native-wh-secret",
    ))
    pro = PaymentProfileRegistry.resolve(cfg, "CHECKOUT_PRO", for_creation=False)
    native = PaymentProfileRegistry.resolve(cfg, "CHECKOUT_API", for_creation=False)

    observed = []

    def handler(req: httpx.Request):
        observed.append((req.url.path, req.headers.get("Authorization")))
        return httpx.Response(200, json={"path": req.url.path})

    with httpx.Client(base_url="https://api.mercadopago.com", transport=httpx.MockTransport(handler)) as client:
        monkeypatch.setattr(mercado_pago, "client", client)

        def call_worker(i: int):
            if i % 2 == 0:
                mercado_pago.request("GET", f"/v1/orders/ORDPRO{i}", profile=pro)
            else:
                mercado_pago.request("GET", f"/v1/orders/ORDNAT{i}", profile=native)

        with ThreadPoolExecutor(max_workers=8) as pool:
            list(pool.map(call_worker, range(24)))

    assert len(observed) == 24
    for path, auth in observed:
        if "ORDPRO" in path:
            assert auth == "Bearer TOKEN-PRO-CONCURRENT-A"
        else:
            assert auth == "Bearer TOKEN-NATIVE-CONCURRENT-B"


def test_medio2_webhook_reconciliation_works_with_creation_disabled(monkeypatch):
    from fastapi.testclient import TestClient
    from app.main import app
    from app.modules.payments import checkout

    monkeypatch.setattr(settings, "mercado_pago_environment", "test")
    monkeypatch.setattr(settings, "mercado_pago_enabled", False)
    monkeypatch.setattr(settings, "mercado_pago_native_payments_enabled", False)
    monkeypatch.setattr(settings, "mp_pro_access_token", SecretStr("PRO-RECON-TOKEN"))
    monkeypatch.setattr(settings, "mp_pro_application_id", 1001)
    monkeypatch.setattr(settings, "mp_pro_collector_id", 555)
    monkeypatch.setattr(settings, "mp_pro_webhook_secret", SecretStr("pro-recon-secret"))
    monkeypatch.setattr(settings, "mp_native_access_token", SecretStr("NATIVE-RECON-TOKEN"))
    monkeypatch.setattr(settings, "mp_native_public_key", "TEST-native-pk")
    monkeypatch.setattr(settings, "mp_native_application_id", 2002)
    monkeypatch.setattr(settings, "mp_native_collector_id", 555)
    monkeypatch.setattr(settings, "mp_native_webhook_secret", SecretStr("native-recon-secret"))

    seen_tokens = []

    def fake_request(method, path, *, profile=None, **kwargs):
        seen_tokens.append((path, profile.access_token.get_secret_value()))
        return {
            "id": "ORDRECON1",
            "type": "online",
            "processing_mode": "automatic" if profile.product == "CHECKOUT_API" else "manual",
            "external_reference": "dg-unknown",
            "total_amount": "10.00",
            "total_paid_amount": "0.00",
            "user_id": 555,
            "currency": "MXN",
            "country_code": "MEX",
            "integration_data": {"application_id": str(profile.application_id)},
            "status": "created",
            "status_detail": "created",
            "last_updated_date": "2026-12-11T20:00:00Z",
            "transactions": {"payments": [], "refunds": [], "chargebacks": []},
        }

    applied = []
    monkeypatch.setattr(mercado_pago, "request", fake_request)
    monkeypatch.setattr(checkout, "apply_payment", lambda db, res, data, **kw: applied.append((res, kw.get("expected_product"))))

    ts = str(int(time.time()))
    manifest = f"id:ORDRECON1;request-id:req-recon;ts:{ts};".encode()
    pro_sig = f"ts={ts},v1={hmac.new(b'pro-recon-secret', manifest, hashlib.sha256).hexdigest()}"
    native_sig = f"ts={ts},v1={hmac.new(b'native-recon-secret', manifest, hashlib.sha256).hexdigest()}"

    client = TestClient(app)
    # Checkout Pro webhook funciona con MERCADO_PAGO_ENABLED=false
    assert client.post(
        "/webhooks/mercado-pago?data.id=ORDRECON1",
        headers={"x-request-id": "req-recon", "x-signature": pro_sig},
    ).status_code == 200
    # Firma cruzada rechazada con 401
    assert client.post(
        "/webhooks/mercado-pago?data.id=ORDRECON1",
        headers={"x-request-id": "req-recon", "x-signature": native_sig},
    ).status_code == 401
    # Checkout API webhook funciona con MERCADO_PAGO_NATIVE_PAYMENTS_ENABLED=false
    assert client.post(
        "/webhooks/mercado-pago/checkout-api?data.id=ORDRECON1",
        headers={"x-request-id": "req-recon", "x-signature": native_sig},
    ).status_code == 200
    # Firma cruzada rechazada con 401
    assert client.post(
        "/webhooks/mercado-pago/checkout-api?data.id=ORDRECON1",
        headers={"x-request-id": "req-recon", "x-signature": pro_sig},
    ).status_code == 401

    assert seen_tokens == [
        ("/v1/orders/ORDRECON1", "PRO-RECON-TOKEN"),
        ("/v1/orders/ORDRECON1", "NATIVE-RECON-TOKEN"),
    ]
    assert applied == [("ORDRECON1", "CHECKOUT_PRO"), ("ORDRECON1", "CHECKOUT_API")]
