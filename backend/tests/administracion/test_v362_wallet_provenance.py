"""Pruebas PostgreSQL de procedencia de carteras y migración d36000200001 (CRÍTICO-1)."""
from uuid import uuid4

import pytest
from fastapi import HTTPException
from pydantic import SecretStr
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from app.core.config import settings
from app.modules.payments import native_routes as wallet
from app.modules.users.model import User


def test_wallet_blocks_application_change_and_null_historical_without_external_calls(factory, monkeypatch):
    monkeypatch.setattr(settings, "mercado_pago_environment", "test")
    monkeypatch.setattr(settings, "mercado_pago_homologacion", True)
    monkeypatch.setattr(settings, "mercado_pago_saved_cards_enabled", True)
    monkeypatch.setattr(settings, "mp_native_public_key", "TEST-app-a-pk")
    monkeypatch.setattr(settings, "mp_native_access_token", SecretStr("TEST-app-a-token"))
    monkeypatch.setattr(settings, "mp_native_collector_id", 501)
    monkeypatch.setattr(settings, "mp_native_application_id", 1001)
    monkeypatch.setattr(settings, "mp_native_webhook_secret", SecretStr("secret-app-a"))

    card_id = uuid4()
    enroll_key = uuid4()
    with factory.begin() as db:
        db.execute(text("INSERT INTO clientes(nombre,usuario_id) VALUES ('Cliente',3) ON CONFLICT (usuario_id) DO NOTHING"))
        wallet_id = db.scalar(text("""INSERT INTO gestion_interna.carteras_mp
            (cliente_id, comercio, ambiente, aplicacion, cliente_externo, estado)
            SELECT id, 501, 'test', 1001, 'custAppA', 'ACTIVA' FROM clientes WHERE usuario_id=3 RETURNING id"""))
        db.execute(text("""INSERT INTO gestion_interna.tarjetas_mp
            (id, cartera_id, tarjeta_externa, marca, ultimos_cuatro, mes, anio, estado)
            VALUES (:id, :w, 'cardAppA', 'visa', '4242', 12, 2090, 'ACTIVA')"""),
            {"id": card_id, "w": wallet_id})
        db.execute(text("""INSERT INTO gestion_interna.altas_tarjeta_mp(cartera_id, clave, tarjeta_id)
            VALUES (:w, :k, :id)"""), {"w": wallet_id, "k": enroll_key, "id": card_id})

    # Cambiar a aplicación nativa B del mismo collector_id (501)
    monkeypatch.setattr(settings, "mp_native_application_id", 2002)
    monkeypatch.setattr(settings, "mp_native_access_token", SecretStr("TEST-app-b-token"))

    external_calls = []
    monkeypatch.setattr(wallet.mercado_pago, "request", lambda *a, **kw: external_calls.append((a, kw)))

    with factory() as db:
        actor = db.get(User, 3)
        for fn in (
            lambda: wallet.cards(db, actor),
            lambda: wallet.delete_card(card_id, db, actor),
            lambda: wallet.set_default(db, actor, card_id),
            lambda: wallet.recover_enrollment(db, actor, enroll_key),
            lambda: wallet.enroll(wallet.CardEnrollment(token="syntheticTokenAppB1234", consentimiento=True), db, actor, uuid4()),
        ):
            with pytest.raises(HTTPException) as exc:
                fn()
            assert exc.value.status_code == 409

    # Cero llamadas externas y la tarjeta histórica se conserva intacta
    assert external_calls == []
    with factory() as db:
        assert db.scalar(text("SELECT estado FROM gestion_interna.tarjetas_mp WHERE id=:id"), {"id": card_id}) == "ACTIVA"

    # Cartera histórica con aplicacion IS NULL también bloqueada con 409 y cero llamadas externas
    with factory.begin() as db:
        db.execute(text("UPDATE gestion_interna.carteras_mp SET aplicacion=NULL WHERE id=:w"), {"w": wallet_id})
    with factory() as db:
        actor = db.get(User, 3)
        with pytest.raises(HTTPException) as exc:
            wallet.cards(db, actor)
        assert exc.value.status_code == 409
    assert external_calls == []


def test_wallet_application_check_constraint_rejects_non_positive(factory):
    with pytest.raises(IntegrityError):
        with factory.begin() as db:
            db.execute(text("INSERT INTO clientes(nombre,usuario_id) VALUES ('Cliente',3) ON CONFLICT (usuario_id) DO NOTHING"))
            db.execute(text("""INSERT INTO gestion_interna.carteras_mp
                (cliente_id, comercio, ambiente, aplicacion, estado)
                SELECT id, 599, 'test', 0, 'CREANDO' FROM clientes WHERE usuario_id=3"""))
