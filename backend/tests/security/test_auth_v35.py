from datetime import datetime, timezone
from types import SimpleNamespace

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi import HTTPException
from sqlalchemy import select

from app.core.config import settings
from app.modules.auth import google, sessions
from app.modules.payments.mercado_pago import checkout_link


@pytest.fixture
def google_credential(monkeypatch, security_db):
    private = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    monkeypatch.setattr(settings, "google_client_ids", ["test-client"])
    monkeypatch.setattr(google.keys, "get_signing_key_from_jwt",
                        lambda token: SimpleNamespace(key=private.public_key()))
    now = int(datetime.now(timezone.utc).timestamp())
    def sign(**overrides):
        claims = dict(sub="stable-id", aud="test-client", iss="https://accounts.google.com",
                      iat=now, exp=now + 300, email="new@example.com", email_verified=True,
                      nonce=google.challenge(security_db))
        return jwt.encode({**claims, **overrides}, private, algorithm="RS256", headers={"kid": "test"})
    return sign


@pytest.mark.parametrize("claims", [{"aud": "foreign"}, {"iss": "foreign"}, {"exp": 1},
                                   {"email_verified": False}, {"azp": "foreign"}, {"sub": ""}])
def test_invalid_identity(google_credential, claims):
    with pytest.raises(HTTPException) as error:
        google.verify(google_credential(**claims))
    assert error.value.status_code == 401


def test_google_session_rotation(security_client, security_db, google_credential):
    client = security_client
    response = client.post("/auth/google", json={"id_token": google_credential()})
    assert response.status_code == 200
    pair = response.json()
    secret = pair["refresh_token"]
    assert secret != security_db.scalar(select(sessions.RefreshSecret.digest))
    renewed = client.post("/auth/refresh", json={"refresh_token": secret})
    assert renewed.status_code == 200
    assert renewed.json()["refresh_token"] != secret
    assert client.post("/auth/refresh", json={"refresh_token": secret}).status_code == 401
    assert client.post("/auth/refresh", json={"refresh_token": renewed.json()["refresh_token"]}).status_code == 401
    headers = {"Authorization": "Bearer " + renewed.json()["access_token"]}
    assert client.get("/auth/me", headers=headers).status_code == 401


def test_checkout_invalid_provider_url():
    with pytest.raises(HTTPException) as error:
        checkout_link("https://[")
    assert error.value.status_code == 503


def test_public_exchange_requires_valid_credentials(security_client, google_credential):
    assert security_client.post("/auth/refresh", json={"refresh_token":"x" * 64}).status_code == 401
    assert security_client.post("/auth/google", json={"id_token":"invalid"}).status_code == 401


def test_devices_and_global_logout(security_client):
    client = security_client
    credentials = dict(email="user3@example.com", password="AuditPassword2026!", persistent_session=True)
    first = client.post("/auth/login", json=credentials).json()
    headers = {"Authorization": "Bearer " + first["access_token"]}
    device, = client.get("/auth/sessions", headers=headers).json()
    sid = device["id"]
    second = client.post("/auth/login", json=credentials).json()
    assert client.delete("/auth/sessions/" + sid, headers=headers).status_code == 204
    assert client.post("/auth/refresh", json={"refresh_token": first["refresh_token"]}).status_code == 401
    assert client.post("/auth/logout", headers={"Authorization": "Bearer " + second["access_token"]}).status_code == 204
    assert client.post("/auth/refresh", json={"refresh_token": second["refresh_token"]}).status_code == 401


def test_explicit_google_link(security_client, google_credential, headers):
    client = security_client
    data = {"id_token": google_credential(email="user3@example.com")}
    assert client.post("/auth/google", json=data).status_code == 409
    assert client.post("/auth/google/link", headers=headers(3), json={**data, "password":"invalid"}).status_code == 401
    assert client.post("/auth/google/link", headers=headers(3),
                       json={**data, "password":"AuditPassword2026!"}).status_code == 204
    assert client.post("/auth/google", json=data).status_code == 401
    assert client.post("/auth/google", json={"id_token":google_credential(email="user3@example.com")}).status_code == 200


def test_google_challenge_contract(security_client, google_credential):
    response = security_client.post("/auth/google/challenge")
    assert response.status_code == 200 and response.headers["cache-control"] == "no-store"
    credential = google_credential(nonce=response.json()["nonce"])
    assert security_client.post("/auth/google", json={"id_token":credential}).status_code == 200
    assert security_client.post("/auth/google", json={"id_token":credential}).status_code == 401
    assert security_client.post("/auth/google", json={"id_token":google_credential(nonce=None)}).status_code == 401


def test_google_wrong_signature(google_credential):
    token = google_credential()
    header, body, signature = token.split(".")
    changed = ("B" if signature[0] == "A" else "A") + signature[1:]
    with pytest.raises(HTTPException) as error:
        google.verify(".".join((header, body, changed)))
    assert error.value.status_code == 401


@pytest.mark.parametrize("change", ["expired", "disabled", "password_reset"])
def test_old_session_rejected_after_access_change(security_client, security_db, change):
    from app.modules.users.model import User
    user = security_db.get(User, 3)
    pair = sessions.issue(security_db, user)
    if change == "expired":
        security_db.get(sessions.DeviceSession, pair["session_id"]).vence = datetime(2001, 1, 1, tzinfo=timezone.utc)
    elif change == "disabled":
        user.activo = False
    else:
        user.session_version += 1
    security_db.commit()
    assert security_client.post("/auth/refresh", json={"refresh_token":pair["refresh_token"]}).status_code == 401


def test_google_never_assigns_staff(security_client, google_credential, headers):
    token = google_credential(email="user1@example.com")
    assert security_client.post("/auth/google", json={"id_token":token, "rol_id":1}).status_code == 422
    assert security_client.post("/auth/google/link", headers=headers(1),
        json={"id_token":token, "password":"AuditPassword2026!"}).status_code == 403


def test_inactive_federated_customer(security_client, security_db, google_credential):
    from app.modules.customers.model import Customer
    from app.modules.users.model import User
    client = security_client
    first = client.post("/auth/google", json={"id_token":google_credential()})
    assert first.status_code == 200
    customer = security_db.scalar(select(Customer).where(Customer.email == "new@example.com"))
    user = security_db.get(User, customer.usuario_id)
    assert customer.activo and user.rol_id == 3
    customer.activo = False
    security_db.commit()
    assert client.post("/auth/refresh", json={"refresh_token":first.json()["refresh_token"]}).status_code == 401
    assert client.post("/auth/google", json={"id_token":google_credential()}).status_code == 403
    customer.activo = True
    user.activo = False
    security_db.commit()
    assert client.post("/auth/google", json={"id_token":google_credential()}).status_code == 403
