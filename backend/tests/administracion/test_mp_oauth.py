import base64
import hashlib
from concurrent.futures import ThreadPoolExecutor
from datetime import timedelta
from threading import Event
from urllib.parse import parse_qs, urlsplit

import httpx
import pytest
from cryptography.fernet import Fernet
from fastapi import HTTPException
from pydantic import SecretStr
from sqlalchemy import text

from app.core.config import settings
from app.core.jwt import create_access_token
from app.modules.administracion import mp_oauth as mp
from .conftest import headers

ROOT = "/administracion/mercado-pago"
ORIGIN = "https://panel.example.org"


@pytest.fixture
def flow(api, factory, monkeypatch):
    with factory.begin() as db:
        db.execute(text("DELETE FROM gestion_interna.mp_oauth"))
        db.execute(text("INSERT INTO gestion_interna.mp_oauth(id) VALUES(1)"))
    for key, value in dict(app_env="staging", mercado_pago_environment="test",
                           mp_oauth_owner_id=1, mp_oauth_client_id=123,
                           mp_oauth_client_secret=SecretStr("integration-fake"),
                           mp_oauth_redirect_uri=ORIGIN+"/mp-callback.html", cors_origins=[ORIGIN],
                           mp_oauth_encryption_key=SecretStr(Fernet.generate_key().decode())).items():
        monkeypatch.setattr(settings, key, value)
    auth = headers()
    calls = []
    reply = dict(access_token="access-fake", refresh_token="refresh-fake", live_mode=False,
                 user_id=999, token_type="bearer", expires_in=15552000)

    def post(url, *, json, timeout, follow_redirects):
        assert url == "https://api.mercadopago.com/oauth/token" and not follow_redirects
        assert json["test_token"] == "true" and json["client_secret"] == "integration-fake"
        calls.append(json)
        return httpx.Response(200, json=reply)

    monkeypatch.setattr(httpx, "post", post)
    return auth, calls, reply


def begin(api, auth):
    result = api.post(ROOT+"/autorizar", headers=auth)
    assert result.status_code == 200, result.text
    url = urlsplit(result.json()["url"])
    assert url.netloc == "auth.mercadopago.com"
    query = parse_qs(url.query)
    assert query["code_challenge_method"] == ["S256"]
    assert query["redirect_uri"] == [ORIGIN+"/mp-callback.html"]
    assert "client_secret" not in query and "code_verifier" not in query
    return query


def finish(api, auth, query):
    return api.post(ROOT+"/callback", json=dict(state=query["state"][0], code="fake"), headers=auth)


def test_owner_session_expiry_and_revoked_state(api, flow, factory, monkeypatch):
    auth, calls, _ = flow
    assert api.get(ROOT).status_code == 401
    assert api.get(ROOT, headers=headers(3)).status_code == 403
    monkeypatch.setattr(settings, "mp_oauth_owner_id", 2)
    assert api.post(ROOT+"/autorizar", headers=auth).status_code == 403
    monkeypatch.setattr(settings, "mp_oauth_owner_id", 1)
    first = begin(api, auth)
    assert api.post(ROOT+"/autorizar", headers=auth).status_code == 429
    with factory.begin() as db:
        db.execute(text("UPDATE gestion_interna.mp_oauth SET limite=now()+interval '5 minutes'"))
    second = begin(api, auth)
    assert finish(api, auth, first).status_code == 400
    other = {"Authorization": "Bearer " + create_access_token(1, timedelta(minutes=2))}
    assert finish(api, other, second).status_code == 400
    with factory.begin() as db:
        db.execute(text("UPDATE gestion_interna.mp_oauth SET limite=now()-interval '1 minute'"))
    assert finish(api, auth, second).status_code == 400
    third = begin(api, auth)
    assert api.post(ROOT+"/callback", headers=auth, json={"state": third["state"][0]}).status_code == 200
    assert finish(api, auth, third).status_code == 400
    monkeypatch.setattr(settings, "app_env", "production")
    assert api.post(ROOT+"/autorizar", headers=auth).status_code == 404
    assert not calls


def test_link_rotate_and_disconnect(api, flow, factory):
    auth, calls, reply = flow
    query = begin(api, auth)
    result = finish(api, auth, query)
    assert result.status_code == 200, result.text
    assert result.json()["vendedor"] == "999" and result.json()["conectado"]
    assert "fake" not in result.text and "token" not in result.text
    assert finish(api, auth, query).status_code == 400
    assert api.post(ROOT+"/autorizar", headers=auth).status_code == 409
    assert len(calls) == 1
    pkce = hashlib.sha256(calls[0]["code_verifier"].encode()).digest()
    assert base64.urlsafe_b64encode(pkce).decode().rstrip("=") == query["code_challenge"][0]
    with factory.begin() as db:
        assert b"fake" not in bytes(mp.current(db)["secreto"])
        with pytest.raises(HTTPException):
            mp.resolve_seller(db, "CHECKOUT_API")
        db.execute(text("UPDATE gestion_interna.mp_oauth SET vence=now()"))
    reply.update(access_token="next-access", refresh_token="next-refresh")
    with factory() as db:
        seller = mp.resolve_seller(db, "CHECKOUT_PRO")
        assert seller.collector_id == 999 and seller.access_token.get_secret_value() == "next-access"
        assert "next-access" not in seller.model_dump_json()
    assert calls[-1]["refresh_token"] == "refresh-fake"
    assert api.post(ROOT+"/desconectar", json={"version": result.json()["version"]}, headers=auth).status_code == 409
    status = api.get(ROOT, headers=auth)
    assert status.headers["cache-control"] == "no-store"
    response = api.post(ROOT+"/desconectar", json={"version": status.json()["version"]}, headers=auth)
    assert response.json()["vendedor"] is None
    with factory() as db:
        assert mp.current(db)["secreto"] is None


@pytest.mark.parametrize("bad", [{"live_mode": True}, {"live_mode": None}, {"refresh_token": ""}])
def test_fail_closed(api, flow, bad):
    auth, calls, reply = flow
    reply.update(bad)
    query = begin(api, auth)
    assert finish(api, auth, query).status_code == 502
    assert finish(api, auth, query).status_code == 400
    assert len(calls) == 1 and not api.get(ROOT, headers=auth).json()["conectado"]


def test_disconnect_wins_during_rotation(api, flow, factory, monkeypatch):
    auth, calls, reply = flow
    version = finish(api, auth, begin(api, auth)).json()["version"]
    with factory.begin() as db:
        db.execute(text("UPDATE gestion_interna.mp_oauth SET vence=now()"))
    started, release = Event(), Event()
    post = httpx.post

    def pause(*args, **kwargs):
        started.set()
        assert release.wait(10)
        return post(*args, **kwargs)

    monkeypatch.setattr(httpx, "post", pause)
    reply["refresh_token"] = "rotated"
    with ThreadPoolExecutor(1) as pool:
        pending = pool.submit(api.post, ROOT+"/renovar", json=dict(version=version), headers=auth)
        try:
            assert started.wait(10)
            assert api.post(ROOT+"/renovar", json=dict(version=version), headers=auth).status_code == 409
            current = api.get(ROOT, headers=auth).json()
            assert api.post(ROOT+"/desconectar", json=dict(version=current["version"]), headers=auth).status_code == 200
        finally:
            release.set()
        assert pending.result().status_code == 409
    assert len(calls) == 2 and not api.get(ROOT, headers=auth).json()["conectado"]


def test_bad_redirect(api, flow, monkeypatch):
    monkeypatch.setattr(settings, "mp_oauth_redirect_uri", "https://other.example.org/mp-callback.html")
    assert api.post(ROOT+"/autorizar", headers=flow[0]).status_code == 503


@pytest.mark.parametrize("reason", ["timeout", "wrong_seller", "same_refresh_token"])
def test_failed_rotation_never_reuses_grant(api, flow, factory, monkeypatch, reason):
    auth, calls, reply = flow
    version = finish(api, auth, begin(api, auth)).json()["version"]
    with factory.begin() as db:
        db.execute(text("UPDATE gestion_interna.mp_oauth SET vence=now()"))
    if reason == "timeout":
        def timeout(*args, **kwargs):
            calls.append(kwargs["json"])
            raise httpx.ReadTimeout("provider")
        monkeypatch.setattr(httpx, "post", timeout)
    if reason == "wrong_seller":
        reply.update(user_id=998, refresh_token="different")
    assert api.post(ROOT+"/renovar", headers=auth, json=dict(version=version)).status_code == 502
    state = api.get(ROOT, headers=auth).json()
    assert not state["conectado"] and state["vendedor"] == "999"
    assert api.post(ROOT+"/renovar", headers=auth, json=dict(version=state["version"])).status_code == 409
    assert len(calls) == 2


def test_key_change_fails_closed_and_allows_disconnect(api, flow, monkeypatch):
    auth, _, _ = flow
    assert finish(api, auth, begin(api, auth)).status_code == 200
    monkeypatch.setattr(settings, "mp_oauth_encryption_key", SecretStr(Fernet.generate_key().decode()))
    state = api.get(ROOT, headers=auth).json()
    assert not state["conectado"] and not state["configurado"]
    assert api.post(ROOT+"/desconectar", headers=auth, json=dict(version=state["version"])).status_code == 200


def test_recent_owner_required(api, flow, monkeypatch):
    from time import time
    monkeypatch.setattr("app.core.admin_auth.time", lambda: time()+360)
    for action in ("/autorizar", "/desconectar", "/renovar"):
        result = api.post(ROOT+action, headers=flow[0], json=dict(version=0))
        assert result.status_code == 403
