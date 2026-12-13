"""Cotización y reserva con Checkout Pro apagado y acceso nativo por cuenta."""
import pytest

from app.core.config import settings
from app.modules.inventory.model import Inventory
from app.modules.payments.model import PaymentMethod
from .test_mobile import ADDRESS, CONFIG, commerce, expect, make_quote
from .test_native_orders import native_profile_fixture


@pytest.fixture
def qa(commerce, native_profile_fixture, security_db, monkeypatch):
    monkeypatch.setattr(settings, "mercado_pago_enabled", False)
    monkeypatch.setattr(settings, "mercado_pago_native_qa_restricted", True)
    monkeypatch.setattr(settings, "mercado_pago_native_qa_allowlist", [3])
    security_db.add(PaymentMethod(codigo="MERCADO_PAGO", nombre="MP", activo=True))
    security_db.commit()
    return commerce


def quote_for(req, branch):
    if branch:
        return make_quote(req, metodo="MERCADO_PAGO", sucursal_id=branch)
    address = expect(req("POST", "/mis-domicilios", body=ADDRESS), 201)
    expect(req("PUT", "/administracion/sucursales/1/reparto", 1, CONFIG))
    return make_quote(req, "DOMICILIO", "MERCADO_PAGO", domicilio_id=address["id"])


@pytest.mark.parametrize("branch", [1, 2, None], ids=["pickup-1", "pickup-2", "delivery"])
def test_native_qa_quote_checkout_and_replay(qa, security_db, branch):
    q = expect(quote_for(qa, branch), 201)
    assert q["metodo"] == "MERCADO_PAGO" and q["sucursal_id"] == (branch or 1)
    body = {"cotizacion_id": q["cotizacion_id"]}
    first = expect(qa("POST", "/movil/checkout", body=body, key="qa-checkout-364"), 201)
    assert expect(qa("POST", "/movil/checkout", body=body, key="qa-checkout-364"), 201) == first
    assert security_db.get(Inventory, branch or 1).cantidad == 18


@pytest.mark.parametrize("branch", [1, None], ids=["pickup", "delivery"])
def test_qa_revoked_before_checkout(qa, security_db, monkeypatch, branch):
    q = expect(quote_for(qa, branch), 201)
    monkeypatch.setattr(settings, "mercado_pago_native_qa_allowlist", [4])
    denied = qa("POST", "/movil/checkout", body={"cotizacion_id": q["cotizacion_id"]},
                key="qa-revoked-364")
    assert denied.status_code == 409 and denied.json()["detail"] == "Mercado Pago deshabilitado"
    assert security_db.get(Inventory, 1).cantidad == 20


@pytest.mark.parametrize("branch", [1, None], ids=["pickup", "delivery"])
def test_qa_denied_at_quote(qa, monkeypatch, branch):
    monkeypatch.setattr(settings, "mercado_pago_native_qa_allowlist", [4])
    denied = quote_for(qa, branch)
    assert denied.status_code == 409 and denied.json()["detail"] == "Mercado Pago deshabilitado"


def test_qa_no_delivery_without_policy(qa):
    address = expect(qa("POST", "/mis-domicilios", body=ADDRESS), 201)
    denied = make_quote(qa, "DOMICILIO", "MERCADO_PAGO", domicilio_id=address["id"])
    assert denied.status_code == 409
    assert denied.json()["detail"] == "Ninguna sucursal elegible para el carrito"
