"""Synthetic .NET HMACSHA256 vectors, independent of the Python signing helpers.

Alphanumeric Order ids are signed in lowercase, as the official notifications guide
requires ("será necesario enviarlo en minúscula"). These are not
captured provider signatures or proof of how a particular emitter signs.
"""
from types import SimpleNamespace

import pytest
from fastapi import HTTPException

from app.modules.payments import mercado_pago
from .test_checkout_pro import order
from .test_native_orders import native_profile_fixture
from .test_mobile import commerce


@pytest.fixture
def fixed_clock(monkeypatch):
    monkeypatch.setattr(mercado_pago, "time", SimpleNamespace(time=lambda: 1700000001))


@pytest.mark.parametrize("resource,ts,digest", [
    ("ORDTST123", "1700000000", "4f5d2cf66769baf264a1891ad0e6ab70d89015237f9c76e29604da8480eea3a6"),
    ("ORDTST123", "1700000000123", "d37e1d4220c659601d8c23ad00d67f853b185b0f7bc6443c20a1c76e77b4b708"),
    ("123456", "1700000000", "970f4fb57c6a950db351dc97d6d97364c2433e1afa2a23b9a0a34bf348dbeb28"),
    ("123456", "1700000000123", "5e5a9b264cc7e471bca6f41459ce902d1ac92d7ec9486d323297e5103dbf43a0"),
])
def test_fixed_vectors(fixed_clock, resource, ts, digest):
    native = resource.startswith("ORD")
    secret = "native-synthetic-key" if native else "synthetic-secret"
    header = f"ts={ts},v1={digest}"
    mercado_pago.verify_signature(resource, "test", header, secret=secret)
    for bad_id, request, bad_ts in [
        (resource + "1", "test", ts),
        (resource, "Test", ts),
        (resource, "test", str(int(ts) + 1)),
    ]:
        with pytest.raises(HTTPException) as exc:
            mercado_pago.verify_signature(bad_id, request, f"ts={bad_ts},v1={digest}", secret=secret)
        assert exc.value.status_code == 401


def test_query_case_and_profile_isolation(order, security_client, fixed_clock, monkeypatch):
    pro = "/webhooks/mercado-pago"
    native = pro + "/checkout-api"
    native_upper = "5d88ff2d72d5802cfd8b54ac56e25e38eb7f6280b6f05aea2b6214d46b4d2884"
    native_lower = "4f5d2cf66769baf264a1891ad0e6ab70d89015237f9c76e29604da8480eea3a6"
    pro_upper = "78c4411a0cac8db93cc8335567420c10912b5b5a075aef7cd8855a1366e8ac92"
    pro_lower = "725f44dc2593d8bfc4e458344a3588315208731159fd0653b818e3626ddd0736"
    calls = []

    def stop_after_verification(method, path, *, profile):
        calls.append((method, path, profile.product))
        raise HTTPException(503, "Synthetic provider offline")

    monkeypatch.setattr(mercado_pago, "request", stop_after_verification)
    for route, digest, product in [
        # Raw uppercase manifests and cross-profile secrets are rejected before any provider call.
        (native, native_upper, None), (pro, pro_upper, None),
        (native, pro_lower, None), (pro, native_lower, None),
        (native, native_lower, "CHECKOUT_API"), (pro, pro_lower, "CHECKOUT_PRO"),
    ]:
        calls.clear()
        response = security_client.post(
            route, params={"data.id": "ORDTST123"}, json={"data": {"id": "ORDOTHER"}},
            headers={"x-request-id": "test", "x-signature": f"ts=1700000000,v1={digest}"},
        )
        assert response.status_code == (503 if product else 401)
        assert calls == ([("GET", "/v1/orders/ORDTST123", product)] if product else [])
