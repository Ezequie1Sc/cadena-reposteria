"""Pruebas de arquitectura multiaplicación, aislamiento de credenciales y QA allowlist (V3.6.2)."""
import hashlib
import hmac
import time
from types import SimpleNamespace

import httpx
import pytest
from fastapi import HTTPException
from pydantic import SecretStr, ValidationError

from app.core.config import Settings, settings
from app.core.payment_profiles import PaymentProfileRegistry
from app.modules.payments import mercado_pago
from app.modules.payments.native_routes import capabilities, native_enabled, wallet_enabled


def _base_env(**overrides):
    data = {
        "app_env": "test",
        "database_url": "postgresql+psycopg://test:test@127.0.0.1:1/disabled",
        "jwt_secret_key": "test-only-key-not-for-deployment-0123456789abcdef",
        "mercado_pago_environment": "test",
    }
    data.update(overrides)
    return data


def test_pro_legacy_works_without_native_and_native_never_inherits_legacy():
    cfg = Settings(**_base_env(
        mercado_pago_enabled=True,
        mercado_pago_homologacion=True,
        mercado_pago_native_payments_enabled=True,
        mercado_pago_saved_cards_enabled=True,
        mercado_pago_access_token="LEGACY-PRO-TOKEN",
        mercado_pago_public_key="LEGACY-PRO-PK",
        mercado_pago_collector_id=1001,
        mercado_pago_application_id=2001,
        mercado_pago_webhook_secret="legacy-pro-secret",
        mercado_pago_native_webhook_secret="legacy-native-secret",
        mercado_pago_notification_url="https://api.example.test/webhooks/mercado-pago",
        mercado_pago_success_url="https://app.example.test/ok",
        mercado_pago_failure_url="https://app.example.test/fail",
        mercado_pago_pending_url="https://app.example.test/pending",
    ))
    pro, pro_diag = PaymentProfileRegistry.diagnose(cfg, "CHECKOUT_PRO")
    native, native_diag = PaymentProfileRegistry.diagnose(cfg, "CHECKOUT_API")

    assert pro is not None and pro.source == "LEGACY_MERCADO_PAGO"
    assert pro_diag.status == "VALIDO" and pro_diag.creation_enabled is True
    # Checkout API NUNCA hereda variables históricas MERCADO_PAGO_*
    assert native is None and native_diag.status == "AUSENTE"
    assert cfg.native_payments_available is False
    assert cfg.saved_cards_available is False


def test_independent_profiles_allow_shared_collector_but_reject_duplicate_app_or_secret():
    valid = Settings(**_base_env(
        mercado_pago_enabled=True,
        mercado_pago_homologacion=True,
        mercado_pago_native_payments_enabled=True,
        mp_pro_access_token="PRO-TOKEN-SECRET",
        mp_pro_application_id=8043810759076007,
        mp_pro_collector_id=555001,
        mp_pro_webhook_secret="pro-webhook-secret",
        mp_native_access_token="NATIVE-TOKEN-SECRET",
        mp_native_public_key="TEST-native-pk-only",
        mp_native_application_id=9000000000000002,
        mp_native_collector_id=555001,  # Mismo vendedor permitido
        mp_native_webhook_secret="native-webhook-secret",
        mercado_pago_notification_url="https://api.example.test/webhooks/mercado-pago",
        mercado_pago_success_url="https://app.example.test/ok",
        mercado_pago_failure_url="https://app.example.test/fail",
        mercado_pago_pending_url="https://app.example.test/pending",
    ))
    pro = PaymentProfileRegistry.resolve(valid, "CHECKOUT_PRO", for_creation=True)
    native = PaymentProfileRegistry.resolve(valid, "CHECKOUT_API", for_creation=True)
    assert pro.collector_id == native.collector_id == 555001
    assert pro.application_id != native.application_id
    assert pro.public_key is None  # Opcional en Checkout Pro
    assert native.public_key == "TEST-native-pk-only"

    # Secretos nunca aparecen en repr/str
    for obj in (valid, pro, native):
        rendered = repr(obj) + str(obj)
        assert "PRO-TOKEN-SECRET" not in rendered
        assert "NATIVE-TOKEN-SECRET" not in rendered
        assert "pro-webhook-secret" not in rendered
        assert "native-webhook-secret" not in rendered

    # Application ID duplicado rechazado
    with pytest.raises(ValidationError, match="Application ID distintos"):
        Settings(**_base_env(
            mp_pro_access_token="PRO-TOKEN-SECRET",
            mp_pro_application_id=8043810759076007,
            mp_pro_collector_id=555001,
            mp_pro_webhook_secret="pro-webhook-secret",
            mp_native_access_token="NATIVE-TOKEN-SECRET",
            mp_native_public_key="TEST-native-pk",
            mp_native_application_id=8043810759076007,
            mp_native_collector_id=555001,
            mp_native_webhook_secret="native-webhook-secret",
        ))

    # Firma secreta compartida rechazada sin exponer el secreto
    with pytest.raises(ValidationError) as exc_info:
        Settings(**_base_env(
            mp_pro_access_token="PRO-TOKEN-SECRET",
            mp_pro_application_id=8043810759076007,
            mp_pro_collector_id=555001,
            mp_pro_webhook_secret="shared-secret-value-xyz",
            mp_native_access_token="NATIVE-TOKEN-SECRET",
            mp_native_public_key="TEST-native-pk",
            mp_native_application_id=9000000000000002,
            mp_native_collector_id=555001,
            mp_native_webhook_secret="shared-secret-value-xyz",
        ))
    assert "shared-secret-value-xyz" not in str(exc_info.value)


def test_partial_mixing_between_mp_pro_and_legacy_is_rejected():
    with pytest.raises(ValidationError, match="Mezcla ambigua"):
        Settings(**_base_env(
            mp_pro_access_token="PRO-PARTIAL-TOKEN",
            mercado_pago_access_token="LEGACY-TOKEN",
            mercado_pago_application_id=2001,
            mercado_pago_collector_id=1001,
            mercado_pago_webhook_secret="legacy-secret",
        ))


def test_incomplete_native_profile_does_not_break_checkout_pro():
    cfg = Settings(**_base_env(
        mercado_pago_enabled=True,
        mp_pro_access_token="PRO-TOKEN",
        mp_pro_application_id=8043810759076007,
        mp_pro_collector_id=555001,
        mp_pro_webhook_secret="pro-secret",
        mp_native_public_key="ONLY-PK-NO-TOKEN",
        mercado_pago_notification_url="https://api.example.test/webhooks/mercado-pago",
        mercado_pago_success_url="https://app.example.test/ok",
        mercado_pago_failure_url="https://app.example.test/fail",
        mercado_pago_pending_url="https://app.example.test/pending",
    ))
    pro, pro_diag = PaymentProfileRegistry.diagnose(cfg, "CHECKOUT_PRO")
    native, native_diag = PaymentProfileRegistry.diagnose(cfg, "CHECKOUT_API")
    assert pro is not None and pro_diag.status == "VALIDO" and pro_diag.creation_enabled is True
    assert native is None and native_diag.status == "INCOMPLETO"
    assert cfg.native_payments_available is False


def test_reconciliation_available_when_creation_disabled():
    cfg = Settings(**_base_env(
        mercado_pago_enabled=False,
        mercado_pago_native_payments_enabled=False,
        mp_pro_access_token="PRO-TOKEN",
        mp_pro_application_id=8043810759076007,
        mp_pro_collector_id=555001,
        mp_pro_webhook_secret="pro-secret",
        mp_native_access_token="NATIVE-TOKEN",
        mp_native_public_key="TEST-native-pk",
        mp_native_application_id=9000000000000002,
        mp_native_collector_id=555001,
        mp_native_webhook_secret="native-secret",
    ))
    _, pro_diag = PaymentProfileRegistry.diagnose(cfg, "CHECKOUT_PRO")
    _, native_diag = PaymentProfileRegistry.diagnose(cfg, "CHECKOUT_API")
    assert pro_diag.creation_enabled is False and pro_diag.reconciliation_available is True
    assert native_diag.creation_enabled is False and native_diag.reconciliation_available is True
    assert PaymentProfileRegistry.resolve(cfg, "CHECKOUT_PRO", for_creation=False).application_id == 8043810759076007
    assert PaymentProfileRegistry.resolve(cfg, "CHECKOUT_API", for_creation=False).application_id == 9000000000000002
    with pytest.raises(HTTPException) as e1:
        PaymentProfileRegistry.resolve(cfg, "CHECKOUT_PRO", for_creation=True)
    assert e1.value.status_code == 503
    with pytest.raises(HTTPException) as e2:
        PaymentProfileRegistry.resolve(cfg, "CHECKOUT_API", for_creation=True)
    assert e2.value.status_code == 503


def test_http_client_uses_exact_profile_token_and_rejects_missing_profile(monkeypatch):
    cfg = Settings(**_base_env(
        mp_pro_access_token="TOKEN-PRO-EXACT",
        mp_pro_application_id=8043810759076007,
        mp_pro_collector_id=555001,
        mp_pro_webhook_secret="pro-secret",
        mp_native_access_token="TOKEN-NATIVE-EXACT",
        mp_native_public_key="TEST-native-pk",
        mp_native_application_id=9000000000000002,
        mp_native_collector_id=555001,
        mp_native_webhook_secret="native-secret",
    ))
    pro = PaymentProfileRegistry.resolve(cfg, "CHECKOUT_PRO", for_creation=False)
    native = PaymentProfileRegistry.resolve(cfg, "CHECKOUT_API", for_creation=False)
    seen_auth = []

    def handler(req: httpx.Request):
        seen_auth.append((req.url.path, req.headers.get("Authorization")))
        return httpx.Response(200, json={"ok": True})

    with httpx.Client(base_url="https://api.mercadopago.com", transport=httpx.MockTransport(handler)) as mock_client:
        monkeypatch.setattr(mercado_pago, "client", mock_client)
        mercado_pago.request("GET", "/v1/orders/ORDPRO1", profile=pro)
        mercado_pago.request("GET", "/v1/orders/ORDNAT1", profile=native)
        with pytest.raises(HTTPException) as missing:
            mercado_pago.request("GET", "/v1/orders/ORDNONE")
        assert missing.value.status_code == 503

    assert seen_auth == [
        ("/v1/orders/ORDPRO1", "Bearer TOKEN-PRO-EXACT"),
        ("/v1/orders/ORDNAT1", "Bearer TOKEN-NATIVE-EXACT"),
    ]


def test_verify_signature_rejects_empty_and_cross_secret():
    ts = str(int(time.time()))
    manifest = f"id:ORD123;request-id:req1;ts:{ts};".encode()
    pro_sig = f"ts={ts},v1={hmac.new(b'pro-secret', manifest, hashlib.sha256).hexdigest()}"
    native_sig = f"ts={ts},v1={hmac.new(b'native-secret', manifest, hashlib.sha256).hexdigest()}"

    mercado_pago.verify_signature("ORD123", "req1", pro_sig, secret="pro-secret")
    mercado_pago.verify_signature("ORD123", "req1", native_sig, secret="native-secret")

    for bad_secret in (None, "", "native-secret"):
        with pytest.raises(HTTPException) as exc:
            mercado_pago.verify_signature("ORD123", "req1", pro_sig, secret=bad_secret)
        assert exc.value.status_code == 401


def test_qa_allowlist_restricts_capabilities_and_direct_dependencies(monkeypatch):
    monkeypatch.setattr(settings, "mercado_pago_environment", "test")
    monkeypatch.setattr(settings, "mercado_pago_homologacion", True)
    monkeypatch.setattr(settings, "mercado_pago_native_payments_enabled", True)
    monkeypatch.setattr(settings, "mercado_pago_saved_cards_enabled", True)
    monkeypatch.setattr(settings, "mp_native_public_key", "TEST-native-qa-pk")
    monkeypatch.setattr(settings, "mp_native_access_token", SecretStr("TEST-native-qa-tok"))
    monkeypatch.setattr(settings, "mp_native_collector_id", 555001)
    monkeypatch.setattr(settings, "mp_native_application_id", 9000000000000002)
    monkeypatch.setattr(settings, "mp_native_webhook_secret", SecretStr("native-qa-secret"))

    # Modo restringido con lista vacía: deniega a todos
    monkeypatch.setattr(settings, "mercado_pago_native_qa_restricted", True)
    monkeypatch.setattr(settings, "mercado_pago_native_qa_allowlist", [])
    caps = capabilities(SimpleNamespace(id=42))
    assert caps.pagos_nativos is False and caps.tarjetas_guardadas is False and caps.public_key is None
    with pytest.raises(HTTPException) as e_nat:
        native_enabled(SimpleNamespace(id=42))
    assert e_nat.value.status_code == 503
    with pytest.raises(HTTPException) as e_wal:
        wallet_enabled(SimpleNamespace(id=42))
    assert e_wal.value.status_code == 503

    # Con usuario autorizado en allowlist: solo ese usuario obtiene capacidades y public_key nativa
    monkeypatch.setattr(settings, "mercado_pago_native_qa_allowlist", [42])
    ok_caps = capabilities(SimpleNamespace(id=42))
    assert ok_caps.pagos_nativos is True and ok_caps.tarjetas_guardadas is True
    assert ok_caps.public_key == "TEST-native-qa-pk"
    native_enabled(SimpleNamespace(id=42))
    wallet_enabled(SimpleNamespace(id=42))

    # Usuario no autorizado sigue bloqueado
    denied_caps = capabilities(SimpleNamespace(id=99))
    assert denied_caps.pagos_nativos is False and denied_caps.tarjetas_guardadas is False and denied_caps.public_key is None
    with pytest.raises(HTTPException):
        native_enabled(SimpleNamespace(id=99))


def test_token_rotation_preserves_context_while_app_change_blocks():
    cfg_v1 = Settings(**_base_env(
        mp_native_access_token="TOKEN-V1",
        mp_native_public_key="PK-V1",
        mp_native_collector_id=555001,
        mp_native_application_id=9000000000000002,
        mp_native_webhook_secret="secret-v1",
    ))
    profile_v1 = PaymentProfileRegistry.resolve(cfg_v1, "CHECKOUT_API", for_creation=False)
    attempt_row = {"producto": "CHECKOUT_API", "solicitud_orden": {"contexto": profile_v1.financial_context}}

    # Rotación de token dentro de la misma aplicación y comercio -> compatible
    cfg_rotated = Settings(**_base_env(
        mp_native_access_token="TOKEN-V2-ROTATED",
        mp_native_public_key="PK-V1",
        mp_native_collector_id=555001,
        mp_native_application_id=9000000000000002,
        mp_native_webhook_secret="secret-v2",
    ))
    resolved = PaymentProfileRegistry.resolve_for_attempt(cfg_rotated, attempt_row)
    assert resolved.access_token.get_secret_value() == "TOKEN-V2-ROTATED"

    # Cambio de Application ID -> incompatible, deriva a revisión (409)
    cfg_new_app = Settings(**_base_env(
        mp_native_access_token="TOKEN-OTHER-APP",
        mp_native_public_key="PK-OTHER-APP",
        mp_native_collector_id=555001,
        mp_native_application_id=9000000000009999,
        mp_native_webhook_secret="secret-other",
    ))
    with pytest.raises(HTTPException) as exc:
        PaymentProfileRegistry.resolve_for_attempt(cfg_new_app, attempt_row)
    assert exc.value.status_code == 409
