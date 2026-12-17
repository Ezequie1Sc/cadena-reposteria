from concurrent.futures import ThreadPoolExecutor
from threading import Barrier
from uuid import uuid4

import pytest
import httpx
from fastapi import HTTPException
from sqlalchemy import text

from app.core.config import settings
from app.modules.payments import native_routes as wallet
from app.modules.users.model import User
from app.modules.auth.rate_limit_model import AuthRateLimit
from sqlalchemy import delete


@pytest.fixture(autouse=True)
def independent_rate_window(factory, monkeypatch):
    from pydantic import SecretStr
    monkeypatch.setattr(settings, "mercado_pago_environment", "test")
    monkeypatch.setattr(settings, "mercado_pago_homologacion", True)
    monkeypatch.setattr(settings, "mercado_pago_saved_cards_enabled", True)
    monkeypatch.setattr(settings, "mp_native_public_key", "TEST-native-pk")
    monkeypatch.setattr(settings, "mp_native_access_token", SecretStr("TEST-native-access"))
    monkeypatch.setattr(settings, "mp_native_collector_id", 200)
    monkeypatch.setattr(settings, "mp_native_application_id", 999)
    monkeypatch.setattr(settings, "mp_native_webhook_secret", SecretStr("native-wallet-secret"))
    with factory.begin() as db:
        db.execute(delete(AuthRateLimit).where(AuthRateLimit.key == "wallet_enroll:3"))


@pytest.mark.parametrize("reason", ["token_expired","invalid_token","token_already_used"])
def test_rejected_enrollment_sanitizes_and_prevents_resend(factory, monkeypatch, reason, caplog):
    seller = {"token_expired":201,"invalid_token":202,"token_already_used":203}[reason]
    monkeypatch.setattr(settings, "mp_native_collector_id", seller)
    marker = "syntheticSensitiveEnrollmentToken"
    calls = []
    def send(request):
        calls.append(request.method)
        return httpx.Response(400,json={"reason":reason,"input":marker})
    with factory.begin() as db:
        db.execute(text("INSERT INTO clientes(nombre,usuario_id) VALUES ('Cliente',3) ON CONFLICT (usuario_id) DO NOTHING"))
        db.execute(text("""INSERT INTO gestion_interna.carteras_mp(cliente_id,comercio,ambiente,aplicacion,cliente_externo,estado)
            SELECT id,:seller,'test',:app,'syntheticOwner','ACTIVA' FROM clientes WHERE usuario_id=3"""),{"seller":seller,"app":settings.mp_native_application_id})
    with httpx.Client(base_url="https://example.invalid",transport=httpx.MockTransport(send)) as client, factory() as db:
        monkeypatch.setattr(wallet.mercado_pago,"client",client)
        key = uuid4()
        for attempt_key, status in [(key,503),(key,409),(uuid4(),409)]:
            with pytest.raises(HTTPException) as error:
                wallet.enroll(wallet.CardEnrollment(token=marker,consentimiento=True),db,db.get(User,3),attempt_key)
            assert error.value.status_code == status
            assert marker not in str(error.value)
        assert calls == ["POST"]
        assert wallet.recover_enrollment(db, db.get(User,3), key).estado == "INCIERTA"
        assert marker not in caplog.text


def test_wallet_private_schema(factory):
    with factory() as db:
        tables = ("carteras_mp", "tarjetas_mp", "altas_tarjeta_mp")
        for name in tables:
            rel = f"gestion_interna.{name}"
            assert db.scalar(text("SELECT relrowsecurity FROM pg_class WHERE oid=to_regclass(:rel)"), {"rel": rel})
            assert not db.scalar(text("""SELECT EXISTS(SELECT FROM pg_roles WHERE rolname IN ('anon','authenticated')
                AND has_table_privilege(rolname,:rel,'SELECT,INSERT,UPDATE,DELETE'))"""), {"rel": rel})
            assert not db.scalar(text("SELECT to_regclass(:rel)"), {"rel": f"public.{name}"})


def test_concurrent_default_and_expired_card(factory, monkeypatch):
    monkeypatch.setattr(settings,"mp_native_collector_id",301)
    ids = [uuid4() for _ in range(3)]
    with factory.begin() as db:
        db.execute(text("INSERT INTO clientes(nombre,usuario_id) VALUES ('Cliente',3) ON CONFLICT (usuario_id) DO NOTHING"))
        owner = db.scalar(text("""INSERT INTO gestion_interna.carteras_mp(cliente_id,comercio,ambiente,aplicacion,cliente_externo,estado)
            SELECT id,301,'test',:app,'syntheticOwner','ACTIVA' FROM clientes WHERE usuario_id=3 RETURNING id"""), {"app": settings.mp_native_application_id})
        for i, card_id in enumerate(ids):
            db.execute(text("""INSERT INTO gestion_interna.tarjetas_mp(id,cartera_id,tarjeta_externa,marca,ultimos_cuatro,mes,anio,estado)
                VALUES (:id,:wallet,:ref,'visa','1234',12,:year,'ACTIVA')"""),
                {"id":card_id,"wallet":owner,"ref":str(i+1),"year":2000 if i==2 else 2090})
    barrier = Barrier(2)
    def choose(card):
        with factory() as db:
            actor = db.get(User,3)
            barrier.wait(timeout=5)
            return wallet.set_default(db,actor,card).id
    with ThreadPoolExecutor(max_workers=2) as pool:
        assert list(pool.map(choose,ids[:2])) == ids[:2]
    with factory() as db:
        with pytest.raises(HTTPException,match="404"):
            wallet.set_default(db,db.get(User,3),ids[2])
        assert db.scalar(text("SELECT count(*) FROM gestion_interna.tarjetas_mp WHERE cartera_id=:wallet AND predeterminada"),
                         {"wallet":owner}) == 1

    monkeypatch.setattr(wallet.mercado_pago, "request", lambda *a, **kw: {
        "id": "1", "customer_id": "syntheticOwner", "user_id": 301, "live_mode": False})
    def remove_or_choose(remove):
        with factory() as db:
            actor = db.get(User, 3)
            barrier.wait(timeout=5)
            if remove:
                wallet.delete_card(ids[0], db, actor)
            else:
                try:
                    wallet.set_default(db, actor, ids[0])
                except HTTPException as exc:
                    assert exc.status_code == 404
    with ThreadPoolExecutor(max_workers=2) as pool:
        list(pool.map(remove_or_choose, (True, False)))
    with factory() as db:
        assert db.execute(text("""SELECT estado,predeterminada FROM gestion_interna.tarjetas_mp
            WHERE id=:id"""), {"id": ids[0]}).one() == ("ELIMINADA", False)


@pytest.mark.parametrize("lost_delete", [False, True])
def test_enrollment_default_delete_and_recovery(factory, monkeypatch, lost_delete):
    monkeypatch.setattr(settings, "mp_native_collector_id", 103 if lost_delete else 101)
    card = {"id": "syntheticCard", "last_four_digits": "1234", "payment_method": {"id": "visa"},
            "expiration_month": 12, "expiration_year": 2090, "customer_id":"syntheticCustomer",
            "user_id":settings.mp_native_collector_id, "live_mode":False}
    calls = []
    def provider(method, path, **kwargs):
        calls.append((method, path))
        if path == "/v1/customers":
            return {"id": "syntheticCustomer", "email": "cliente@example.org"}
        if lost_delete and method == "DELETE":
            raise HTTPException(503)
        if lost_delete and kwargs.get("missing_ok"):
            return None
        if kwargs.get("expected_type") is list:
            return []
        if path == "/v1/customers/syntheticCustomer":
            return {"id":"syntheticCustomer"}
        return card
    monkeypatch.setattr(wallet.mercado_pago, "request", provider)
    with factory() as db:
        db.execute(text("INSERT INTO clientes(nombre,usuario_id) VALUES ('Cliente',3),('Otro',2) ON CONFLICT (usuario_id) DO NOTHING"))
        db.commit()
        actor = db.get(User, 3)
        key = uuid4()
        data = wallet.CardEnrollment(token="syntheticEnrollmentToken", consentimiento=True)
        first = wallet.enroll(data, db, actor, key)
        assert wallet.recover_enrollment(db, actor, key).tarjeta.id == first.id
        with pytest.raises(HTTPException, match="404"):
            wallet.recover_enrollment(db, db.get(User, 2), key)
        assert first.id == wallet.enroll(data, db, actor, key).id
        assert len(calls) == 3
        assert wallet.set_default(db, actor, first.id).predeterminada
        with pytest.raises(HTTPException, match="404"):
            wallet.set_default(db, db.get(User, 2), first.id)
        if lost_delete:
            with pytest.raises(HTTPException, match="503"):
                wallet.delete_card(first.id, db, actor)
            assert wallet.cards(db, actor)[0].estado == "ELIMINACION_INCIERTA"
        wallet.delete_card(first.id, db, actor)
        wallet.delete_card(first.id, db, actor)
        assert wallet.cards(db, actor) == []
        assert len(calls) == (7 if lost_delete else 4)


def test_concurrent_uncertain_customer_creation(factory, monkeypatch):
    monkeypatch.setattr(settings, "mp_native_collector_id", 102)
    with factory.begin() as db:
        db.execute(text("INSERT INTO clientes(nombre,usuario_id) VALUES ('Cliente',3) ON CONFLICT (usuario_id) DO NOTHING"))
    calls = []
    def lost(method, path, **kwargs):
        calls.append(path)
        raise HTTPException(503)
    monkeypatch.setattr(wallet.mercado_pago, "request", lost)
    barrier = Barrier(2)
    def create():
        from app.core.payment_profiles import PaymentProfileRegistry
        profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_API", for_creation=False)
        with factory() as db:
            actor = db.get(User, 3)
            barrier.wait(timeout=5)
            with pytest.raises(HTTPException) as error:
                wallet.ensure_wallet(db, actor, profile=profile)
            return error.value.status_code
    with ThreadPoolExecutor(max_workers=2) as pool:
        results = list(pool.map(lambda _: create(), range(2)))
    assert sorted(results) == [409, 503]
    assert calls == ["/v1/customers"]


def test_saved_card_charge_and_independent_enrollment_failure(factory, monkeypatch):
    from pydantic import SecretStr
    from app.core import config
    from app.modules.mobile import service
    from app.modules.mobile.schemas import Confirm, QuoteRequest
    from app.shared.commerce import utcnow
    monkeypatch.setattr(config, "ANDROID_ORDERS_VALIDATED", True)
    monkeypatch.setattr(config, "CUSTOMERS_CARDS_VALIDATED", True)
    monkeypatch.setattr(settings, "mercado_pago_native_payments_enabled", True)
    monkeypatch.setattr(settings, "mercado_pago_saved_cards_enabled", True)
    monkeypatch.setattr(settings, "mp_native_application_id", 99)
    monkeypatch.setattr(settings, "mp_native_collector_id", 104)
    monkeypatch.setattr(settings, "mp_native_webhook_secret", SecretStr("synthetic-native-secret"))
    monkeypatch.setattr(settings, "mp_native_public_key", "synthetic-native-pk")
    monkeypatch.setattr(settings, "mp_native_access_token", SecretStr("synthetic-native-token"))
    card_id = uuid4()
    with factory.begin() as db:
        db.execute(text("INSERT INTO clientes(nombre,usuario_id) VALUES ('Cliente',3),('Otro',2) ON CONFLICT (usuario_id) DO NOTHING"))
        wallet_id = db.scalar(text("""INSERT INTO gestion_interna.carteras_mp(cliente_id,comercio,ambiente,aplicacion,cliente_externo,estado)
            SELECT id,104,'test',99,'syntheticOwner','ACTIVA' FROM clientes WHERE usuario_id=3 RETURNING id"""))
        db.execute(text("""INSERT INTO gestion_interna.tarjetas_mp(id,cartera_id,tarjeta_externa,marca,ultimos_cuatro,mes,anio,estado)
            VALUES (:id,:wallet,'syntheticRef','visa','1234',12,2090,'ACTIVA')"""), {"id":card_id,"wallet":wallet_id})
        product = db.scalar(text("INSERT INTO productos(categoria_id,nombre,sku,precio) VALUES (1,'Test','NATIVE',20) RETURNING id"))
        db.execute(text("INSERT INTO inventarios(producto_id,sucursal_id,cantidad) VALUES (:id,1,3)"), {"id":product})
    creations = []
    def provider(method, path, **kwargs):
        if method == "GET" and path.endswith("/syntheticRef"):
            return {"id":"syntheticRef","customer_id":"syntheticOwner","user_id":104,
                    "live_mode":False,"payment_method":{"id":"visa"}}
        if path != "/v1/orders":
            raise HTTPException(503)
        body = kwargs["json"]
        creations.append(path)
        assert body["payer"]["customer_id"] == "syntheticOwner"
        # The app reports NO_DISPONIBLE while MOBILE_VALIDATED is False: never ask MP for a challenge.
        assert "config" not in body
        assert "transaction_security" not in str(body)
        return dict(id="ORDWALLET",status="processed",status_detail="accredited",currency="MXN",
                    total_amount="20",total_paid_amount="20",country_code="MEX",type="online",
                    processing_mode="automatic",integration_data={"application_id":99},user_id=104,
                    transactions={"payments":[dict(id="PAYWALLET",amount="20",paid_amount="20",
                                                   status="processed",status_detail="accredited")]},
                    external_reference=body["external_reference"], last_updated_date=utcnow().isoformat())
    monkeypatch.setattr(wallet.mercado_pago, "request", provider)
    with factory() as db:
        actor = db.get(User,3)
        quote = service.estimate(db,actor,QuoteRequest(modalidad="RECOGIDA",metodo="MERCADO_PAGO",
            sucursal_id=1,productos=[dict(producto_id=product,cantidad=1)]),None)
        oid = service.checkout(db,actor,Confirm(cotizacion_id=quote["cotizacion_id"]),str(uuid4()))["pedido_id"]
        body = wallet.CardPayment(token="syntheticPaymentToken",marca="visa",tipo="credit_card",tarjeta_id=card_id)
        with pytest.raises(HTTPException, match="404"):
            wallet.pay(oid,body,db,db.get(User,2),uuid4())
        key = uuid4()
        assert wallet.pay(oid,body,db,actor,key).estado == "APROBADO"
        with pytest.raises(HTTPException, match="503"):
            wallet.enroll(wallet.CardEnrollment(token="syntheticSeparateToken",consentimiento=True),db,actor,uuid4())
        assert wallet.pay(oid,body,db,actor,key).estado == "APROBADO"
        assert creations == ["/v1/orders"]
