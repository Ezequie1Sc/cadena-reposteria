"""Tickets del ambiente de demostración (Staging) frente al ticket comercial."""

from decimal import Decimal

import pytest

from app.core.config import settings
from app.modules.payments.model import Payment
from app.modules.tickets.schemas import TicketResponse
from app.modules.tickets.service import DEMO_NOTICE
from tests.commercial.test_workflows import confirm, payment, sale

COMMERCIAL = TicketResponse.model_fields["aviso"].default
SANDBOX = "Pago electrónico simulado (Mercado Pago Sandbox)"
INTERNAL = "Pago registrado en demostración, sin cargo electrónico"


@pytest.fixture
def ticket(security_client, security_db, headers, legacy_seed_client):
    c = security_client
    s = sale(c, headers)
    cash = payment(c, headers, s["id"])
    assert confirm(c, headers, cash["id"]).status_code == 200
    security_db.add(
        Payment(
            venta_id=s["id"],
            metodo_pago_id=cash["metodo_pago_id"],
            proveedor="MERCADO_PAGO",
            monto=Decimal("1.00"),
            estado="RECHAZADO",
            referencia="dg-sandbox-prueba",
        )
    )
    security_db.commit()
    t = c.post(f"/tickets/venta/{s['id']}", headers=headers(2))
    assert t.status_code == 200, t.text

    def read(env, monkeypatch):
        monkeypatch.setattr(settings, "app_env", env)
        data = c.get(f"/tickets/{t.json()['id']}", headers=headers(3)).json()
        html = c.get(f"/tickets/{t.json()['id']}/imprimir", headers=headers(3)).text
        return data, html

    return read


def _lines(html):
    return [line for line in html.split("<li>")[1:]]


def test_demo_ticket_marks_document_and_each_payment(ticket, monkeypatch):
    data, html = ticket("staging", monkeypatch)
    assert data["aviso"] == DEMO_NOTICE
    assert "DEMOSTRACIÓN · SIN VALOR COMERCIAL" in html and DEMO_NOTICE in html
    cash, mp = _lines(html)
    assert INTERNAL in cash and "Sandbox" not in cash
    assert SANDBOX in mp and "dg-sandbox-prueba" in mp


@pytest.mark.parametrize("env", ["production", "test"])
def test_commercial_ticket_is_unchanged(ticket, monkeypatch, env):
    data, html = ticket(env, monkeypatch)
    assert data["aviso"] == COMMERCIAL and DEMO_NOTICE not in html
    assert "DEMOSTRACIÓN" not in html and "Sandbox" not in html
    assert INTERNAL not in html and "No es CFDI" in html


def test_production_html_matches_pre_demo_format(ticket, monkeypatch):
    _, production = ticket("production", monkeypatch)
    _, baseline = ticket("test", monkeypatch)
    assert production == baseline
