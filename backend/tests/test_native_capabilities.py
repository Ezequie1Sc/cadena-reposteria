from fastapi.testclient import TestClient
import json
import os
from pathlib import Path
import subprocess
import sys
import pytest

from app.core.config import settings
from app.main import app
from app.modules.payments.native_routes import capabilities


def test_capabilities_require_authenticated_client():
    response = TestClient(app).get("/movil/pagos/capacidades")
    assert response.status_code in {401, 403}


@pytest.mark.parametrize("path", ["/movil/cartera/tarjetas", "/movil/pedidos/1/pagos-nativos"])
def test_card_routes_bound_json_before_parsing(path):
    client = TestClient(app)
    assert client.post(path,files={"token":("sample","synthetic")}).status_code == 415
    assert client.post(path,content=(b" " * 2048 for _ in range(3)),
                       headers={"content-type":"application/json"}).status_code == 413


@pytest.mark.parametrize("checkout", [True, False])
@pytest.mark.parametrize("native", [True, False])
@pytest.mark.parametrize("saved", [True, False])
def test_android_release_gate(monkeypatch, checkout, native, saved):
    monkeypatch.setattr(settings, "mercado_pago_enabled", checkout)
    monkeypatch.setattr(settings, "mercado_pago_native_payments_enabled", native)
    monkeypatch.setattr(settings, "mercado_pago_saved_cards_enabled", saved)
    monkeypatch.setattr(settings, "mercado_pago_public_key", "synthetic-public-key")
    assert capabilities(object()).model_dump() == {
        "checkout_pro": checkout,
        "pagos_nativos": False,
        "tarjetas_guardadas": False,
        "marcas": [],
        "autenticacion_adicional": "NO_DISPONIBLE",
        "public_key": None,
    }


def export_openapi_profile(enabled):
    root = Path(__file__).resolve().parents[1]
    code = (
        "import json\n"
        "from app.main import app\n"
        "print(json.dumps(app.openapi(), ensure_ascii=False))\n"
    )
    env = os.environ.copy()
    env.update({
        "APP_ENV": "test",
        "DATABASE_URL": "postgresql+psycopg://test:test@127.0.0.1:55432/disabled",
        "JWT_SECRET_KEY": "test-only-key-not-for-deployment-0123456789abcdef",
        "DOCS_ENABLED": "true",
        "ADMINISTRACION_HABILITADA": "true" if enabled else "false",
    })
    result = subprocess.run(
        [sys.executable, "-c", code],
        cwd=root,
        env=env,
        capture_output=True,
        text=True,
        check=True,
    )
    return json.loads(result.stdout)


def test_openapi_contract_compatibility_profiles_and_previous_routes():
    disabled = export_openapi_profile(False)
    enabled = export_openapi_profile(True)

    http_methods = {"get", "post", "put", "patch", "delete", "options", "head", "trace"}

    def operations(spec):
        return {
            (path, method)
            for path, path_item in spec["paths"].items()
            for method in path_item
            if method in http_methods
        }

    assert len(disabled["paths"]) == 135
    assert len(enabled["paths"]) == 143
    assert len(operations(disabled)) == 174
    assert len(operations(enabled)) == 184

    root = Path(__file__).resolve().parents[1]
    with (root / "docs" / "DulceGestion-Backend-V3.6.0-OpenAPI.json").open(
        "r", encoding="utf-8"
    ) as source:
        previous = json.load(source)

    previous_operations = operations(previous)
    enabled_operations = operations(enabled)
    assert previous_operations <= enabled_operations

    previous_schemas = set(previous.get("components", {}).get("schemas", {}))
    enabled_schemas = set(enabled.get("components", {}).get("schemas", {}))
    assert previous_schemas <= enabled_schemas


@pytest.mark.parametrize("native,saved", [(True, False), (False, True), (True, True)])
def test_isolated_homologation(monkeypatch, native, saved):
    from pydantic import SecretStr
    monkeypatch.setattr(settings, "mercado_pago_environment", "test")
    monkeypatch.setattr(settings, "mercado_pago_homologacion", True)
    monkeypatch.setattr(settings, "mercado_pago_native_payments_enabled", native)
    monkeypatch.setattr(settings, "mercado_pago_saved_cards_enabled", saved)
    monkeypatch.setattr(settings, "mp_native_public_key", "fixture-native-pk")
    monkeypatch.setattr(settings, "mp_native_access_token", SecretStr("fixture-native-token"))
    monkeypatch.setattr(settings, "mp_native_collector_id", 123)
    monkeypatch.setattr(settings, "mp_native_application_id", 321)
    monkeypatch.setattr(settings, "mp_native_webhook_secret", SecretStr("native-secret"))
    assert settings.native_payments_available is native
    assert settings.saved_cards_available is saved
    monkeypatch.setattr(settings, "mp_native_webhook_secret", None)
    assert not settings.native_payments_available
    assert not settings.saved_cards_available
    monkeypatch.setattr(settings, "mp_native_webhook_secret", SecretStr("native-secret"))
    monkeypatch.setattr(settings, "app_env", "production")
    assert not settings.saved_cards_available
    assert not settings.native_payments_available


@pytest.mark.parametrize("missing", ["public_key", "access_token", "collector_id", "application_id", "webhook_secret"])
def test_missing_account_disables_both_products(monkeypatch, missing):
    from pydantic import SecretStr
    monkeypatch.setattr(settings, "mercado_pago_environment", "test")
    monkeypatch.setattr(settings, "mercado_pago_homologacion", True)
    monkeypatch.setattr(settings, "mercado_pago_native_payments_enabled", True)
    monkeypatch.setattr(settings, "mercado_pago_saved_cards_enabled", True)
    monkeypatch.setattr(settings, "mp_native_public_key", "fixture-native-pk")
    monkeypatch.setattr(settings, "mp_native_access_token", SecretStr("fixture-native-token"))
    monkeypatch.setattr(settings, "mp_native_collector_id", 123)
    monkeypatch.setattr(settings, "mp_native_application_id", 321)
    monkeypatch.setattr(settings, "mp_native_webhook_secret", SecretStr("native-secret"))
    monkeypatch.setattr(settings, "mp_native_" + missing, None)
    assert not settings.native_payments_available
    assert not settings.saved_cards_available
    assert capabilities(object()).public_key is None


def test_current_openapi_artifacts_match_full_application():
    spec = export_openapi_profile(True)
    assert spec["info"]["version"] == "3.6.5"
    docs = Path(__file__).resolve().parents[1] / "docs"
    for name in ("openapi.json", "DulceGestion-Backend-V3.6.5-OpenAPI.json"):
        assert json.loads((docs / name).read_bytes()) == spec
    responses = spec["paths"]["/movil/pedidos/{oid}/pagos-nativos/{pid}/3ds"]["post"]["responses"]
    assert set(responses["200"]["content"]) == {"text/html"}
    assert "content" not in responses["204"]
    for code in ("401", "403", "404", "409", "422", "429", "500", "503"):
        assert set(responses[code]["content"]) == {"application/json"}
    old = json.loads((docs / "DulceGestion-Backend-V3.6.4-OpenAPI.json").read_bytes())
    for path, methods in old["paths"].items():
        assert methods.keys() <= spec["paths"][path].keys()
    for path in ("/movil/cartera/tarjetas/resolucion", "/movil/pedidos/{oid}/pagos-nativos/resolucion"):
        op = spec["paths"][path]["post"]
        assert op["security"]
        assert {"Idempotency-Key", "X-Financial-Context"} <= {
            p["name"] for p in op["parameters"] if p["required"] and p["in"] == "header"}
