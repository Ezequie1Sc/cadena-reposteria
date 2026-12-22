"""PG real, only synthetic gateway responses."""
import hmac
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import timedelta
from threading import Barrier
from uuid import uuid4

import pytest
from fastapi import HTTPException
from pydantic import SecretStr
from sqlalchemy import select, text

from app.core.config import settings
from app.core.payment_profiles import PaymentProfileRegistry, SANDBOX_APP, SANDBOX_SELLER, LEGACY_APP
from app.modules.mobile import service
from app.modules.mobile.model import mp_keys
from app.modules.mobile.schemas import Confirm, QuoteRequest
from app.modules.payments import native_routes as api, profile_recovery as recovery
from app.modules.users.model import User
from app.shared.commerce import utcnow
from .test_native_wallet import independent_rate_window


@pytest.fixture
def cutover(factory, monkeypatch):
    monkeypatch.setattr(settings, "app_env", "staging")
    monkeypatch.setattr(settings, "mp_native_collector_id", SANDBOX_SELLER)
    monkeypatch.setattr(settings, "mp_native_application_id", SANDBOX_APP)
    monkeypatch.setattr(settings, "mercado_pago_native_qa_allowlist", [3])
    monkeypatch.setattr(settings, "mercado_pago_native_payments_enabled", True)
    profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_API")
    with factory.begin() as db:
        db.execute(text("INSERT INTO clientes(nombre,usuario_id) VALUES ('Test',3) ON CONFLICT DO NOTHING"))
    return profile, profile.model_copy(update={"application_id": LEGACY_APP})


def test_wallet_attestation_and_single_restart(factory, monkeypatch, cutover):
    profile, old = cutover
    key = uuid4()
    with factory.begin() as db:
        actor = db.get(User, 3)
        context = api.financial_keys.context(actor, old)
        api.financial_keys.decide(db, actor, old, key, None, token=SecretStr("synthetic-previous"))
        wid, cid = db.execute(text("""INSERT INTO gestion_interna.carteras_mp
            (cliente_id,comercio,ambiente,aplicacion,estado)
            SELECT id,:seller,'test',:app,'CREANDO' FROM clientes WHERE usuario_id=3 RETURNING id,cliente_id"""),
            dict(seller=SANDBOX_SELLER, app=LEGACY_APP)).one()
    args = dict(uid=3, wid=wid, key=key, context=context, evidence="a"*64)
    with factory() as db:
        for decision in ("EMPTY_SEARCH", "TIMEOUT"):
            with pytest.raises(HTTPException):
                recovery.recover_wallet(db, **args, decision=decision)
        def wrong(method, path, **kwargs):
            assert method == "GET"
            return {"id": "other", "email": "cliente@example.org"}
        monkeypatch.setattr(api.mercado_pago, "request", wrong)
        with pytest.raises(HTTPException):
            recovery.recover_wallet(db, **args, decision="CUSTOMER_VERIFICADO", customer="synthetic")
        recovery.recover_wallet(db, **args, decision="NO_CREADO_POR_MP")
        with pytest.raises(HTTPException):
            recovery.recover_wallet(db, **args, decision="NO_CREADO_POR_MP")
        assert api.recover_enrollment(db, db.get(User, 3), key).estado == "SIN_ENVIO_TARJETA"
        with pytest.raises(HTTPException):
            api.financial_keys.decide(db, db.get(User, 3), profile, key, None, close=True)
        db.rollback()
        assert db.scalar(select(mp_keys.c.contexto).where(mp_keys.c.clave == str(key))) == context
    race = Barrier(2)
    def claim(_):
        with factory.begin() as db:
            race.wait(timeout=5)
            db.execute(text("SELECT FROM gestion_interna.carteras_mp WHERE id=:id FOR UPDATE"), {"id": wid})
            return recovery.claim_restart(db, wid, cid, profile)
    with ThreadPoolExecutor(2) as pool:
        assert set(pool.map(claim, range(2))) == {wid, None}


def test_verified_customer_requires_provider_identity(factory, monkeypatch, cutover):
    profile, old = cutover
    key = uuid4()
    with factory.begin() as db:
        uid = db.scalar(text("""INSERT INTO usuarios(rol_id,nombre,apellido,email,password_hash)
            VALUES (3,'Test','QA','wallet365@example.org','!') RETURNING id"""))
        monkeypatch.setattr(settings, "mercado_pago_native_qa_allowlist", [uid])
        db.execute(text("INSERT INTO clientes(nombre,usuario_id) VALUES ('Test',:uid)"), {"uid": uid})
        actor = db.get(User, uid)
        context = api.financial_keys.context(actor, old)
        api.financial_keys.decide(db, actor, old, key, None, token=SecretStr("synthetic-other"))
        wid = db.scalar(text("""INSERT INTO gestion_interna.carteras_mp
            (cliente_id,comercio,ambiente,aplicacion,estado)
            SELECT id,:seller,'test',:app,'CREANDO' FROM clientes WHERE usuario_id=:uid RETURNING id"""),
            dict(seller=SANDBOX_SELLER, app=LEGACY_APP, uid=uid))
    args = dict(uid=uid, wid=wid, key=key, context=context, evidence="c"*64,
                customer="verified", decision="CUSTOMER_VERIFICADO")
    result = dict(id="verified", email="wallet365@example.org")
    def get(method, path, **kwargs):
        assert (method, path) == ("GET", "/v1/customers/verified")
        return result
    monkeypatch.setattr(api.mercado_pago, "request", get)
    with factory() as db:
        with pytest.raises(HTTPException):
            recovery.recover_wallet(db, **args)
        result.update(user_id=SANDBOX_SELLER, application_id=SANDBOX_APP)
        recovery.recover_wallet(db, **args)
        assert api.wallet_for(db, db.get(User, uid), profile=profile) == wid
        assert not api.financial_keys.context(db.get(User, uid), profile) == context
        with pytest.raises(HTTPException):
            api.financial_keys.verify_context(db.get(User, uid), profile, None)


def test_historical_order_exact_binding_and_webhook(factory, monkeypatch, cutover):
    profile, old = cutover
    key = uuid4()
    with factory.begin() as db:
        product = db.scalar(text("""INSERT INTO productos(categoria_id,nombre,sku,precio)
            VALUES (1,'Test','REC365',20) RETURNING id"""))
        db.execute(text("INSERT INTO inventarios(producto_id,sucursal_id,cantidad) VALUES (:p,1,3)"), {"p": product})
    with factory() as db:
        actor = db.get(User, 3)
        ctx = api.financial_keys.context(actor, old)
        quote = service.estimate(db, actor, QuoteRequest(modalidad="RECOGIDA", metodo="MERCADO_PAGO",
            sucursal_id=1, productos=[dict(producto_id=product, cantidad=1)]), None)
        oid = service.checkout(db, actor, Confirm(cotizacion_id=quote["cotizacion_id"]), str(uuid4()))["pedido_id"]
        pid, _ = api.checkout.reserve(db, actor, oid, str(key), native_intent={"marca":"visa"},
                                      profile=old, token=SecretStr("synthetic-old-order"))
        db.execute(api.mp_attempt.update().where(api.mp_attempt.c.pago_id == pid).values(estado="CONCILIACION"))
        db.commit()
        row = api.checkout.attempt(db, pid)
        assert not recovery.compatible(db, row, profile)
        total = row["solicitud_orden"]["total_amount"]
        data = dict(id="ORDQA365", external_reference=row["referencia"], type="online",
                    processing_mode="automatic", country_code="MEX", currency="MXN", user_id=SANDBOX_SELLER,
                    integration_data={"application_id":SANDBOX_APP}, total_amount=total, total_paid_amount="0",
                    status="action_required", status_detail="pending_challenge", last_updated_date=utcnow(),
                    transactions={"payments":[dict(id="PAY365", amount=total, status="pending",
                                                    status_detail="pending_challenge")]})
        def get(method, path, **kwargs):
            assert method == "GET"
            if path == "/v1/orders":
                return {"paging":{"total":1}, "data":[data]}
            assert path == "/v1/orders/ORDQA365"
            return data
        monkeypatch.setattr(api.mercado_pago, "request", get)
        args = dict(uid=3, oid=oid, pid=pid, key=key, context=ctx, order_id="ORDQA365", evidence="b"*64)
        with pytest.raises(HTTPException):
            recovery.recover_order(db, **args, transaction_id="OTHER")
        with pytest.raises(HTTPException):
            api.checkout.apply_payment(db, data["id"], data, profile=profile)
        recovery.recover_order(db, **args, transaction_id="PAY365")
        current = api.checkout.attempt(db, pid)
        assert current["estado"] == "CHALLENGE_PENDIENTE"
        # La conciliación usa el perfil Sandbox verificado, sin confiar en el ID legado.
        from app.core import sandbox_identity
        monkeypatch.setattr(sandbox_identity, "_verified", {})
        monkeypatch.setattr(sandbox_identity, "account_owner", lambda active: SANDBOX_SELLER)
        assert api.checkout.reconcile_attempt(db, pid, close_expired=True) is None
        assert current["solicitud_orden"] == row["solicitud_orden"]
        assert not recovery.compatible(db, dict(current, referencia="changed"), profile)
        recovered = api.recover_payment(oid, db, actor, key)
        assert recovered.estado_intento == "CHALLENGE_PENDIENTE"
        assert recovered.estado == "PENDIENTE" and recovered.accion == "REVISION"
        assert recovered.puede_reintentar is False and recovered.operacion_incierta is False
        assert recovered.estado_reserva == "ACTIVA"
        assert "estado_intento" not in api.read_payment(oid, pid, db, actor).model_dump()
        def counts():
            return tuple(db.scalar(text(query)) for query in (
                "SELECT count(*) FROM ventas", "SELECT count(*) FROM movimientos_inventario"))
        before = counts()
        recovery.recover_order(db, **args, transaction_id="PAY365")
        with pytest.raises(HTTPException) as error:
            api.authenticate_payment(oid, pid, db, actor, key)
        assert error.value.status_code == 503
        monkeypatch.setattr(api.three_ds, "MOBILE_VALIDATED", True)
        data["created_date"] = utcnow().isoformat()
        data["transactions"]["payments"][0]["payment_method"] = {"transaction_security": {
            "url": "https://www.mercadopago.com.mx/auth/card/validation/pages/remedies/synthetic"}}
        response = api.authenticate_payment(oid, pid, db, actor, key)
        assert b"<iframe" in response.body
        assert db.get(api.Payment, pid).estado == "PENDIENTE"
        data.update(status="processed", status_detail="accredited", total_paid_amount=total,
                    last_updated_date=utcnow()+timedelta(seconds=1))
        data["transactions"]["payments"][0].update(status="processed", status_detail="accredited", paid_amount=total)
        ts = int(time.time())
        manifest = f"id:ordqa365;request-id:test;ts:{ts};"
        signature = hmac.new(profile.webhook_secret.get_secret_value().encode(), manifest.encode(), "sha256")
        with pytest.raises(HTTPException):
            api.native_notification(db, "ORDQA365", "bad", "test")
        for _ in range(2):
            api.native_notification(db, "ORDQA365", f"ts={ts},v1={signature.hexdigest()}", "test")
        api.checkout.reconcile_attempt(db, pid)
        assert db.get(api.Payment, pid, populate_existing=True).estado == "APROBADO"
        assert db.scalar(text("SELECT count(*) FROM tickets")) == 1
        assert counts() == before
        assert db.scalar(text("SELECT cantidad FROM inventarios WHERE producto_id=:p"), {"p":product}) == 2
        assert db.scalar(select(mp_keys.c.contexto).where(mp_keys.c.clave == str(key))) == ctx
