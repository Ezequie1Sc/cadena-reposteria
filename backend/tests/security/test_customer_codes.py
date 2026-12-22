import re
from datetime import datetime, timedelta, timezone

import httpx
import pytest
from sqlalchemy import select

from app.core.config import settings
from app.modules.auth.access_model import CustomerCode
from app.modules.auth import customer_codes
from app.modules.users.model import User

ROOT = "/auth/clientes/"
EMAIL = "user3@example.com"
NEW = "Dulces-del-sur-2026!"


@pytest.fixture
def sent(monkeypatch):
    monkeypatch.setattr(settings, "app_env", "staging")
    monkeypatch.setattr(settings, "resend_api_key", "synthetic")
    monkeypatch.setattr(settings, "correo_remitente", "noreply@example.com")
    codes = []

    def send(url, **kwargs):
        assert url == "https://api.resend.com/emails"
        assert kwargs["headers"]["Idempotency-Key"]
        codes.append(re.search(r"[0-9]{6}", kwargs["json"]["text"]).group())
        return httpx.Response(200, json={"id": "fake"})

    monkeypatch.setattr(httpx, "post", send)
    return codes


def request(client, email=EMAIL, purpose="recuperacion"):
    return client.post(ROOT + "solicitar-codigo", json={"email": email, "proposito": purpose})


def reset(client, code):
    return client.post(ROOT + "restablecer-contrasena", json=dict(email=EMAIL, codigo=code, password=NEW))


def test_recovery_private_single_use(security_client, security_db, sent, headers):
    client = security_client
    answers = [request(client, e) for e in (EMAIL, "missing@example.com", "user1@example.com")]
    assert [r.status_code for r in answers] == [202] * 3
    assert len({r.text for r in answers}) == len(sent) == 1
    assert sent[0] not in answers[0].text
    user = security_db.get(User, 3)
    old = user.session_version
    assert reset(client, sent[0]).status_code == 204
    assert user.session_version == old + 1
    assert reset(client, sent[0]).status_code == 400
    assert client.get("/auth/me", headers=headers(3)).status_code == 401
    assert client.post("/auth/login", json=dict(email=EMAIL, password=NEW)).status_code == 200


def test_registration_requires_bound_proof(security_client, sent):
    client = security_client
    email = "alta@example.com"
    user = dict(nombre="Ana", apellido="Paz", email=email, password=NEW)
    assert client.post("/auth/register", json=user).status_code == 400
    assert request(client, email, "registro").status_code == 202
    data = dict(email=email, codigo=sent[0])
    reply = client.post(ROOT + "verificar-correo", json=data)
    assert reply.status_code == 200, reply.text
    assert client.post(ROOT + "verificar-correo", json=data).status_code == 400
    user.update(reply.json())
    assert client.post("/auth/register", json=dict(user, email="otro@example.com")).status_code == 400
    assert client.post("/auth/register", json=user).status_code == 201
    assert client.post("/auth/register", json=user).status_code == 400


def test_expiry_attempts_resend_and_limits(security_client, security_db, sent, monkeypatch):
    client = security_client
    codes = iter([123456, 234567, 345678])
    monkeypatch.setattr(customer_codes.secrets, "randbelow", lambda n: next(codes))
    request(client)
    request(client)
    assert reset(client, sent[0]).status_code == 400
    for _ in range(settings.codigo_max_intentos - 1):
        assert reset(client, "999999").status_code == 400
    assert reset(client, sent[1]).status_code == 400
    request(client)
    row = security_db.scalar(select(CustomerCode))
    row.vence = datetime.now(timezone.utc) - timedelta(seconds=1)
    security_db.commit()
    assert reset(client, sent[2]).status_code == 400
    response = request(client, EMAIL.upper())
    assert response.status_code == 429 and int(response.headers["retry-after"]) > 0


def test_google_demo_public_audience(security_client, monkeypatch, sent):
    audience = "123-test.apps.googleusercontent.com"
    monkeypatch.setattr(settings, "google_client_ids", [audience])
    response = security_client.post("/auth/google/challenge")
    assert response.json()["web_client_id"] == audience and response.json()["nonce"]
    monkeypatch.setattr(settings, "google_client_ids", [audience, "other"])
    assert "web_client_id" not in security_client.post("/auth/google/challenge").json()


def test_mail_failure_does_not_leak(security_client, sent, monkeypatch, caplog):
    def unavailable(*args):
        raise httpx.ReadTimeout("provider")
    monkeypatch.setattr(customer_codes, "send_resend", unavailable)
    assert request(security_client).status_code == 202
    assert "customer_mail_failed" in caplog.text and EMAIL not in caplog.text
    monkeypatch.setattr(settings, "resend_api_key", None)
    assert request(security_client).status_code == 503


def test_google_only_customer_cannot_create_password(security_client, security_db, sent):
    user = security_db.get(User, 3)
    user.password_hash = "!federated"
    security_db.commit()
    assert request(security_client).status_code == 202
    assert not sent
    assert reset(security_client, "123456").status_code == 400
    assert user.password_hash == "!federated"


def test_expired_proof_cannot_register(security_client, security_db, sent):
    email = "alta@example.com"
    request(security_client, email, "registro")
    proof = security_client.post(ROOT + "verificar-correo", json=dict(email=email, codigo=sent[0])).json()
    row = security_db.scalar(select(CustomerCode))
    row.vence = datetime.now(timezone.utc) - timedelta(seconds=1)
    security_db.commit()
    user = dict(nombre="Ana", apellido="Paz", email=email, password=NEW, **proof)
    assert security_client.post("/auth/register", json=user).status_code == 400
