"""Carreras sobre tablas migradas. Solo el transporte del proveedor es simulado."""
from concurrent.futures import ThreadPoolExecutor
from threading import Event
from time import monotonic, sleep
from uuid import uuid4

import pytest
from fastapi import HTTPException
from sqlalchemy import text

from app.core.config import settings
from app.modules.mobile import service
from app.modules.mobile.schemas import Confirm, QuoteRequest
from app.modules.payments import native_routes as api
from app.modules.users.model import User
from .test_native_wallet import independent_rate_window


@pytest.mark.parametrize("payment", [True, False])
@pytest.mark.parametrize("close_first", [True, False])
def test_decision_under_contention(factory, monkeypatch, payment, close_first):
    seller = 700 + 2 * payment + close_first
    monkeypatch.setattr(settings, "mp_native_collector_id", seller)
    monkeypatch.setattr(settings, "mercado_pago_native_payments_enabled", True)
    key = uuid4()
    calls = []

    def lost(method, path, **kwargs):
        calls.append((method, path))
        raise HTTPException(503)

    monkeypatch.setattr(api.mercado_pago, "request", lost)
    with factory.begin() as db:
        db.execute(text("INSERT INTO clientes(nombre,usuario_id) VALUES ('Test',3) ON CONFLICT DO NOTHING"))
        db.execute(text("""INSERT INTO gestion_interna.carteras_mp
            (cliente_id,comercio,ambiente,aplicacion,cliente_externo,estado)
            SELECT id,:s,'test',999,'customer','ACTIVA' FROM clientes WHERE usuario_id=3"""), {"s": seller})
        if payment:
            pid = db.scalar(text("""INSERT INTO productos(categoria_id,nombre,sku,precio)
                VALUES (1,'Test',:sku,20) RETURNING id"""), {"sku": f"REC{seller}"})
            db.execute(text("INSERT INTO inventarios(producto_id,sucursal_id,cantidad) VALUES (:p,1,3)"), {"p": pid})
    with factory() as db:
        actor = db.get(User, 3)
        ctx = api.financial_context(actor).contexto
        if payment:
            quote = service.estimate(db, actor, QuoteRequest(modalidad="RECOGIDA", metodo="MERCADO_PAGO",
                sucursal_id=1, productos=[dict(producto_id=pid, cantidad=1)]), None)
            oid = service.checkout(db, actor, Confirm(cotizacion_id=quote["cotizacion_id"]), str(uuid4()))["pedido_id"]

    entered, release = Event(), Event()
    published = {True: Event(), False: Event()}
    pids = {}
    original = api.financial_keys.decide

    def pause(*args, **kwargs):
        fresh = original(*args, **kwargs)
        if fresh and not entered.is_set():
            entered.set()
            assert release.wait(15)
        return fresh

    monkeypatch.setattr(api.financial_keys, "decide", pause)

    def request(close):
        # Mantener el mismo backend PostgreSQL incluso tras el commit del rate limit.
        with factory.kw["bind"].connect() as connection, factory(bind=connection) as db:
            pids[close] = db.scalar(text("SELECT pg_backend_pid()"))
            published[close].set()
            actor = db.get(User, 3)
            try:
                if payment:
                    if close:
                        return api.resolve_payment(oid, db, actor, key, ctx).estado
                    body = api.CardPayment(token="syntheticPaymentToken", marca="visa", tipo="credit_card")
                    return api.pay(oid, body, db, actor, key, ctx).accion
                if close:
                    return api.resolve_enrollment(db, actor, key, ctx).estado
                body = api.CardEnrollment(token="syntheticCardToken", consentimiento=True)
                return api.enroll(body, db, actor, key, ctx)
            except HTTPException as exc:
                return exc.status_code

    with ThreadPoolExecutor(2) as pool:
        winner = pool.submit(request, close_first)
        assert entered.wait(10)
        loser = pool.submit(request, not close_first)
        try:
            with factory() as observer:
                deadline = monotonic() + 8
                for ready in published.values():
                    assert ready.wait(max(0, deadline - monotonic()))
                blocker, waiter = pids[close_first], pids[not close_first]
                assert blocker != waiter
                while not observer.scalar(
                    text("SELECT :blocker = ANY(pg_blocking_pids(:waiter))"),
                    {"blocker": blocker, "waiter": waiter},
                ):
                    assert monotonic() < deadline
                    sleep(0.02)
        finally:
            release.set()
        assert winner.result(12) == ("CERRADA_SIN_ENVIO" if close_first else "REVISION" if payment else 503)
        assert loser.result(12) == 409
    assert request(True) == ("CERRADA_SIN_ENVIO" if close_first else 409)
    assert request(False) == (409 if close_first or not payment else "REVISION")
    # Contention never produces a second payment POST. After the single ambiguous POST
    # the backend only reads (GET /v1/orders by reference) to reconcile it.
    posts = [c for c in calls if c[0] == "POST"]
    assert len(posts) == (0 if close_first else 1)
    assert all(c == ("GET", "/v1/orders") for c in calls if c[0] != "POST")
    assert (len(calls) > len(posts)) is (not close_first and payment)
    with factory() as db:
        assert db.scalar(text("SELECT cerrada FROM gestion_interna.claves_mp WHERE clave=:k"),
                         {"k": str(key)}) is close_first
        assert db.scalar(text("SELECT relrowsecurity FROM pg_class WHERE oid='gestion_interna.claves_mp'::regclass"))


def test_terminal_retention_and_scope(factory):
    from alembic import command
    from alembic.config import Config
    from sqlalchemy.exc import DBAPIError

    key = uuid4()
    with factory.begin() as db:
        db.execute(text("INSERT INTO clientes(nombre,usuario_id) VALUES ('Test',3) ON CONFLICT DO NOTHING"))
        actor = db.get(User, 3)
        profile = api.PaymentProfileRegistry.resolve(settings, "CHECKOUT_API")
        api.financial_keys.decide(db, actor, profile, key, None, close=True)
    with factory() as db:
        for user, oid, change in [(2, None, {}), (3, 42, {}), (3, None, {"application_id": 111}),
                                  (3, None, {"environment": "production"}), (3, None, {"collector_id": 888})]:
            with pytest.raises(HTTPException, match="409"):
                api.financial_keys.decide(db, db.get(User, user), profile.model_copy(update=change),
                                          key, oid, close=True)
    with pytest.raises(DBAPIError, match="Conservar las decisiones"):
        with factory.kw["bind"].begin() as conn:
            cfg = Config("alembic.ini")
            cfg.attributes["connection"] = conn
            command.downgrade(cfg, "d36000200001")
    with factory() as db:
        assert db.scalar(text("SELECT cerrada FROM gestion_interna.claves_mp WHERE clave=:k"), {"k": str(key)})


def test_same_token_different_operation(factory):
    from pydantic import SecretStr

    with factory.begin() as db:
        profile = api.PaymentProfileRegistry.resolve(settings, "CHECKOUT_API")
        actor = db.get(User, 3)
        token = SecretStr("syntheticTokenSinglePurpose")
        assert api.financial_keys.decide(db, actor, profile, uuid4(), None, token=token)
        with pytest.raises(HTTPException, match="409"):
            api.financial_keys.decide(db, actor, profile, uuid4(), 123, token=token)
