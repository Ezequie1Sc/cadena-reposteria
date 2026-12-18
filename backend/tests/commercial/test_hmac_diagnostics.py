"""V3.6.7: el diagnóstico HMAC temporal solo observa, nunca autentica ni filtra valores."""
import hashlib
import hmac
import itertools
from types import SimpleNamespace

import pytest
from fastapi import HTTPException
from pydantic import SecretStr, ValidationError
from starlette.datastructures import Headers, QueryParams

from app.core.config import Settings, settings
from app.modules.payments import hmac_diagnostics, mercado_pago
from .test_checkout_pro import order
from .test_native_orders import native_profile_fixture
from .test_mobile import commerce

NOW = 1700000001
TS = "1700000000"
SECRET = "native-synthetic-key"
OTHER = "synthetic-secret"
RID = "0f6c2b8e-6a8d-4a4e-9a4f-3c1d2e5b7a90"
RES = "ORDTST123"
SENSITIVE = (SECRET, OTHER, RID, RES, RES.lower())


def sign(secret, resource=RES.lower(), request_id=RID, ts=TS):
    # Default: canonical manifest (lowercase id), the one Mercado Pago signs and the verifier accepts.
    manifest = f"id:{resource};request-id:{request_id};ts:{ts};"
    return hmac.new(secret.encode(), manifest.encode(), hashlib.sha256).hexdigest()


@pytest.fixture
def logs(monkeypatch):
    out = []
    monkeypatch.setattr(mercado_pago, "time", SimpleNamespace(time=lambda: NOW))
    monkeypatch.setattr(mercado_pago, "log_hmac", lambda cat, prof, **f: out.append((cat, prof, f)))
    monkeypatch.delenv("MP_NATIVE_WEBHOOK_SECRET", raising=False)
    return out


def cfg(cross=False, env="staging", alternate=OTHER, monkeypatch=None):
    if monkeypatch is not None:
        monkeypatch.setattr(hmac_diagnostics, "_alternate_secret", lambda c, p: alternate)
    return SimpleNamespace(app_env=env, mp_webhook_hmac_diagnostics=True,
                           mp_webhook_hmac_diagnostics_cross_profile=cross)


def request(query="data.id=" + RES, headers=()):
    return SimpleNamespace(query_params=QueryParams(query), headers=Headers(raw=[
        (k.encode(), v.encode()) for k, v in (("x-signature", "x"), ("x-request-id", RID), *headers)]))


def run(digest, *, secret=SECRET, resource=RES, config=None, req=None, logs):
    profile = SimpleNamespace(source="MP_NATIVE")
    diagnose = hmac_diagnostics.build(req or request(), profile, "CHECKOUT_API", cfg=config or cfg())
    with pytest.raises(HTTPException) as exc:
        mercado_pago.verify_signature(resource, RID, f"ts={TS},v1={digest}", secret=secret,
                                      log_profile="CHECKOUT_API", diagnose=diagnose)
    assert exc.value.status_code == 401
    assert [c for c, *_ in logs][-1] == "hmac_mismatch"
    assert all(c != "valid" for c, *_ in logs)
    diag = [f for c, _, f in logs if c == "diagnostic"]
    assert len(diag) == 1
    text = repr(logs)
    assert not any(s in text for s in SENSITIVE) and digest not in text
    assert set(diag[0].values()) <= {"true", "false", "na"}
    return diag[0]


def test_control_unrelated_signature(logs):
    d = run(sign("unrelated"), logs=logs)
    assert d["original_match"] == d["trimmed_secret_match"] == d["raw_case_resource_match"] == "false"
    assert d["alternate_profile_match"] == "na"
    assert d["env_present"] == "false" and d["env_matches_resolved"] == "na"


def test_trimmed_secret_variant(logs):
    d = run(sign(SECRET), secret=SECRET + "\n", logs=logs)
    assert d["original_match"] == "false" and d["trimmed_secret_match"] == "true"
    assert d["secret_edge_whitespace"] == d["secret_has_newline"] == "true"
    assert d["secret_inner_whitespace"] == "false"


def test_raw_case_resource_variant(logs):
    d = run(sign(SECRET, resource=RES), logs=logs)
    assert d["original_match"] == "false" and d["raw_case_resource_match"] == "true"


def test_alternate_profile_variant_requires_explicit_flag(logs, monkeypatch):
    d = run(sign(OTHER), config=cfg(cross=False, monkeypatch=monkeypatch), logs=logs)
    assert d["alternate_profile_match"] == "na"
    logs.clear()
    d = run(sign(OTHER), config=cfg(cross=True, monkeypatch=monkeypatch), logs=logs)
    assert d["original_match"] == "false" and d["alternate_profile_match"] == "true"


def test_env_versus_resolved_secret(logs, monkeypatch):
    monkeypatch.setenv("MP_NATIVE_WEBHOOK_SECRET", SECRET)
    assert run(sign("x"), logs=logs)["env_matches_resolved"] == "true"
    logs.clear()
    monkeypatch.setenv("MP_NATIVE_WEBHOOK_SECRET", SECRET + " ")
    d = run(sign("x"), logs=logs)
    assert d["env_present"] == "true" and d["env_matches_resolved"] == "false"


def test_duplicate_parameters_and_headers(logs):
    d = run(sign("x"), logs=logs)
    assert d["dup_data_id"] == d["dup_signature"] == d["dup_request_id"] == "false"
    logs.clear()
    req = request("data.id=ORDTST123&data.id=ORDOTHER", (("x-signature", "y"), ("x-request-id", "z")))
    d = run(sign("x"), req=req, logs=logs)
    assert d["dup_data_id"] == d["dup_signature"] == d["dup_request_id"] == "true"


# Toda combinación salvo la única firma válida para el verificador original.
@pytest.mark.parametrize("secret,signer,resource", [c for c in itertools.product(
    [SECRET, SECRET + "\n", " " + SECRET], [SECRET, OTHER, "unrelated"], [RES.lower(), RES])
    if c != (SECRET, SECRET, RES.lower())])
def test_no_variant_authenticates_a_rejected_signature(logs, monkeypatch, secret, signer, resource):
    digest = sign(signer, resource=resource)
    run(digest, secret=secret, config=cfg(cross=True, monkeypatch=monkeypatch), logs=logs)


def test_diagnostic_failure_keeps_401(logs):
    def broken(**_):
        raise RuntimeError("boom")
    with pytest.raises(HTTPException) as exc:
        mercado_pago.verify_signature(RES, RID, f"ts={TS},v1={sign('x')}", secret=SECRET, diagnose=broken)
    assert exc.value.status_code == 401
    bad = SimpleNamespace(query_params=None, headers=None)
    diagnose = hmac_diagnostics.build(bad, SimpleNamespace(source="MP_NATIVE"), "CHECKOUT_API", cfg=cfg())
    with pytest.raises(HTTPException):
        mercado_pago.verify_signature(RES, RID, f"ts={TS},v1={sign('x')}", secret=SECRET, diagnose=diagnose)
    assert ("diagnostic_error", "CHECKOUT_API", {"error": "AttributeError"}) in logs


def test_not_invoked_on_valid_or_earlier_rejections(logs):
    calls = []
    spy = lambda **kw: calls.append(kw)
    mercado_pago.verify_signature(RES, RID, f"ts={TS},v1={sign(SECRET)}", secret=SECRET, diagnose=spy)
    with pytest.raises(HTTPException):
        mercado_pago.verify_signature(RES, RID, f"ts=1600000000,v1={sign(SECRET)}", secret=SECRET, diagnose=spy)
    assert calls == []


@pytest.mark.parametrize("env,flag,expected", [
    ("staging", True, True), ("staging", False, False), ("production", True, False),
    ("development", True, False), ("test", True, False),
])
def test_enabled_only_in_staging(env, flag, expected):
    config = SimpleNamespace(app_env=env, mp_webhook_hmac_diagnostics=flag)
    assert hmac_diagnostics.enabled(config) is expected
    assert (hmac_diagnostics.build(None, None, "CHECKOUT_API", cfg=config) is None) is not expected


def test_disabled_by_default():
    assert settings.mp_webhook_hmac_diagnostics is False
    assert settings.mp_webhook_hmac_diagnostics_cross_profile is False
    assert hmac_diagnostics.enabled() is False


@pytest.mark.parametrize("values", [
    {"app_env": "production", "mp_webhook_hmac_diagnostics": True},
    {"app_env": "development", "mp_webhook_hmac_diagnostics": True},
    {"app_env": "production", "mp_webhook_hmac_diagnostics_cross_profile": True},
])
def test_configuration_refuses_outside_staging(values):
    with pytest.raises(ValidationError):
        Settings(_env_file=None, **values)


def test_cross_profile_requires_main_diagnostic():
    # Incluso en Staging, la comparación entre perfiles no se activa sola.
    with pytest.raises(ValidationError, match="requiere MP_WEBHOOK_HMAC_DIAGNOSTICS"):
        Settings(_env_file=None, app_env="staging", mp_webhook_hmac_diagnostics_cross_profile=True)
    both = Settings(_env_file=None, app_env="staging", mp_webhook_hmac_diagnostics=True,
                    mp_webhook_hmac_diagnostics_cross_profile=True)
    assert hmac_diagnostics.enabled(both) is True


def test_route_rejects_with_diagnostic_and_never_queries_provider(order, security_client, logs, monkeypatch):
    monkeypatch.setattr(hmac_diagnostics, "enabled", lambda cfg=None: True)
    monkeypatch.setattr(settings, "mp_webhook_hmac_diagnostics_cross_profile", True)
    monkeypatch.setattr(settings, "mp_pro_webhook_secret", SecretStr(OTHER))
    calls = []
    monkeypatch.setattr(mercado_pago, "request", lambda *a, **k: calls.append(a))
    for digest in (sign(OTHER), sign(SECRET, resource=RES)):
        logs.clear()
        response = security_client.post(
            "/webhooks/mercado-pago/checkout-api", params={"data.id": RES},
            headers={"x-request-id": RID, "x-signature": f"ts={TS},v1={digest}"})
        assert response.status_code == 401
        assert [c for c, *_ in logs] == ["diagnostic", "hmac_mismatch"]
    assert calls == []
