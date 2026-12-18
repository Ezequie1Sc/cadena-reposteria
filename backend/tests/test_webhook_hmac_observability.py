import hashlib
import hmac
import logging
from types import SimpleNamespace

import pytest
from fastapi import HTTPException
from fastapi.security import APIKeyHeader
from fastapi.testclient import TestClient

from app.main import app
from app.modules.payments import mercado_pago

SECRET = "s" * 64
RESOURCE = "ORDHMAC123"
REQUEST_ID = "req-hmac-observability"
# Reloj fijo: los vectores parametrizados se crean al recolectar y no deben caducar
# si la suite tarda más que la ventana de 300 s antes de ejecutarlos.
FIXED_NOW = 1700000000


def sign(ts, secret=SECRET, resource=RESOURCE, request_id=REQUEST_ID):
    manifest = f"id:{resource.lower()};request-id:{request_id};ts:{ts};".encode()
    return hmac.new(secret.encode(), manifest, hashlib.sha256).hexdigest()


class Capture(logging.Handler):
    def __init__(self):
        super().__init__(logging.DEBUG)
        self.records = []

    def emit(self, record):
        self.records.append(record)


@pytest.fixture(autouse=True)
def fixed_clock(monkeypatch):
    clock = {"now": FIXED_NOW}
    monkeypatch.setattr(mercado_pago, "time", SimpleNamespace(time=lambda: clock["now"]))
    return clock


@pytest.fixture
def captured():
    # Handler aislado: fileConfig de Alembic desactiva loggers existentes en el mismo proceso.
    logger = mercado_pago.hmac_logger
    handler, was_disabled = Capture(), logger.disabled
    logger.disabled = False
    logger.addHandler(handler)
    yield handler
    logger.removeHandler(handler)
    logger.disabled = was_disabled


def text(handler):
    return "\n".join(r.getMessage() for r in handler.records)


def now_ts():
    return str(FIXED_NOW)


def cases():
    ts = now_ts()
    good = sign(ts)
    return [
        ("secret_missing", dict(secret=""), f"ts={ts},v1={good}", "Firma inválida"),
        ("signature_malformed", {}, "x" * 513, "Firma inválida"),
        ("signature_malformed", {}, f"ts={ts},v1=nothex", "Firma inválida"),
        ("signature_malformed", {}, f"ts={ts},ts={ts},v1={good}", "Firma inválida"),
        ("resource_invalid", dict(resource="ord-bad"), f"ts={ts},v1={good}", "Notificación inválida"),
        ("request_id_invalid", dict(request_id="bad id!"), f"ts={ts},v1={good}", "Notificación inválida"),
        ("timestamp_invalid", {}, f"ts=12345,v1={good}", "Firma inválida"),
        ("timestamp_expired", {}, f"ts={int(ts) - 301},v1={sign(str(int(ts) - 301))}", "Firma inválida"),
        ("hmac_mismatch", {}, f"ts={ts},v1={sign(ts, secret='otro')}", "Firma inválida"),
    ]


@pytest.mark.parametrize("category,override,signature,detail", cases())
def test_rejections_keep_http_contract_and_log_sanitized_category(captured, category, override, signature, detail):
    args = dict(resource=RESOURCE, request_id=REQUEST_ID, secret=SECRET) | override
    with pytest.raises(HTTPException) as exc:
        mercado_pago.verify_signature(args["resource"], args["request_id"], signature,
                                      secret=args["secret"], log_profile="CHECKOUT_API")
    assert (exc.value.status_code, exc.value.detail) == (401, detail)
    out = text(captured)
    assert f"category={category} " in out and "profile=CHECKOUT_API" in out
    assert captured.records[-1].levelno == logging.WARNING
    assert f"secret_configured={category != 'secret_missing'}" in out
    for sensitive in (SECRET, signature, signature[-64:], args["resource"], args["request_id"], "manifest", "id:"):
        assert sensitive not in out


def test_valid_signature_logs_info_without_sensitive_data(captured):
    ts = now_ts()
    digest = sign(ts)
    mercado_pago.verify_signature(RESOURCE, REQUEST_ID, f"ts={ts},v1={digest}", secret=SECRET,
                                  log_profile="CHECKOUT_PRO")
    out = text(captured)
    assert "category=valid profile=CHECKOUT_PRO" in out and "resource_kind=order" in out
    assert captured.records[-1].levelno == logging.INFO
    for sensitive in (SECRET, digest, RESOURCE, REQUEST_ID):
        assert sensitive not in out


def test_expired_with_correct_hmac_is_not_reported_as_mismatch(captured):
    ts = str(FIXED_NOW - 400)
    with pytest.raises(HTTPException):
        mercado_pago.verify_signature(RESOURCE, REQUEST_ID, f"ts={ts},v1={sign(ts)}", secret=SECRET)
    out = text(captured)
    assert "timestamp_expired" in out and "hmac_mismatch" not in out and "profile=unknown" in out


@pytest.mark.parametrize("elapsed", [0, 299, 301, 3600])
def test_parametrized_vectors_do_not_depend_on_collection_time(captured, fixed_clock, elapsed):
    # Regresión: simula una suite que tarda `elapsed` segundos entre la recolección y la ejecución.
    real_collection = cases()
    time_module_now = FIXED_NOW + elapsed
    assert cases() == real_collection  # vectores deterministas, sin reloj real
    mismatch = next(c for c in real_collection if c[0] == "hmac_mismatch")
    with pytest.raises(HTTPException) as exc:
        mercado_pago.verify_signature(RESOURCE, REQUEST_ID, mismatch[2], secret=SECRET)
    assert exc.value.status_code == 401 and "category=hmac_mismatch " in text(captured)
    # La ventana de 300 s sigue vigente frente al reloj controlado.
    fixed_clock["now"] = time_module_now
    captured.records.clear()
    with pytest.raises(HTTPException):
        mercado_pago.verify_signature(RESOURCE, REQUEST_ID, mismatch[2], secret=SECRET)
    expected = "hmac_mismatch" if elapsed <= 300 else "timestamp_expired"
    assert f"category={expected} " in text(captured)


@pytest.mark.parametrize("path,profile", [
    ("/webhooks/mercado-pago", "CHECKOUT_PRO"),
    ("/webhooks/mercado-pago/checkout-api", "CHECKOUT_API"),
])
def test_missing_signature_header_is_logged_and_keeps_original_response(captured, path, profile):
    expected = APIKeyHeader(name="x-signature").make_not_authenticated_error()
    response = TestClient(app).post(f"{path}?data.id={RESOURCE}", headers={"x-request-id": REQUEST_ID})
    assert response.status_code == expected.status_code
    assert response.json() == {"detail": expected.detail}
    out = text(captured)
    assert f"category=signature_missing profile={profile}" in out
    assert RESOURCE not in out and REQUEST_ID not in out


def test_logger_emits_without_root_configuration():
    # Render arranca con Uvicorn, que no configura handlers para loggers de la aplicación.
    logger = mercado_pago.hmac_logger
    assert logger.level == logging.INFO and logger.propagate is False
    assert any(isinstance(h, logging.StreamHandler) for h in logger.handlers)


def raw_sign(manifest, secret=SECRET):
    return hmac.new(secret.encode(), manifest.encode(), hashlib.sha256).hexdigest()


def test_alphanumeric_id_is_signed_in_lowercase():
    # Official rule: an uppercase data.id is validated in lowercase.
    ts = now_ts()
    digest = raw_sign(f"id:ordhmac123;request-id:{REQUEST_ID};ts:{ts};")
    mercado_pago.verify_signature("ORDHMAC123", REQUEST_ID, f"ts={ts},v1={digest}", secret=SECRET)


def test_manifest_with_raw_uppercase_id_is_rejected(captured):
    ts = now_ts()
    digest = raw_sign(f"id:ORDHMAC123;request-id:{REQUEST_ID};ts:{ts};")
    with pytest.raises(HTTPException) as exc:
        mercado_pago.verify_signature("ORDHMAC123", REQUEST_ID, f"ts={ts},v1={digest}", secret=SECRET)
    assert exc.value.status_code == 401 and "category=hmac_mismatch" in text(captured)


def test_lowercase_signature_does_not_authorize_another_order():
    ts = now_ts()
    digest = raw_sign(f"id:ordhmac123;request-id:{REQUEST_ID};ts:{ts};")
    with pytest.raises(HTTPException) as exc:
        mercado_pago.verify_signature("ORDHMAC124", REQUEST_ID, f"ts={ts},v1={digest}", secret=SECRET)
    assert exc.value.status_code == 401


def test_numeric_payment_ids_are_unchanged():
    ts = now_ts()
    digest = raw_sign(f"id:123456789;request-id:{REQUEST_ID};ts:{ts};")
    mercado_pago.verify_signature("123456789", REQUEST_ID, f"ts={ts},v1={digest}", secret=SECRET)
