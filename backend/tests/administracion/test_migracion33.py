from alembic import command
from alembic.config import Config
from sqlalchemy import text


def test_checkout_round_trip(factory):
    engine = factory.kw["bind"]
    with engine.begin() as conn:
        cfg = Config("alembic.ini")
        cfg.attributes["connection"] = conn
        command.downgrade(cfg, "d32000100001")
        assert conn.scalar(text("SELECT to_regclass('gestion_interna.eventos_mp')")) is None
        command.upgrade(cfg, "head")
        assert conn.scalar(text("SELECT version_num FROM alembic_version")) == "d36000200001"
        assert conn.scalar(text("SELECT count(*) FROM metodos_pago WHERE codigo='MERCADO_PAGO'")) == 1


def test_upgrade_preserves_v33_financial_history(factory):
    with factory.kw["bind"].begin() as conn:
        cfg = Config("alembic.ini")
        cfg.attributes["connection"] = conn
        command.downgrade(cfg, "d33000100001")
        conn.execute(text("""INSERT INTO gestion_interna.eventos_mp
            (pago_externo,version,estado,resultado,moneda,monto,reembolsado)
            VALUES ('123456', now(),'PENDIENTE','REFERENCIA_DESCONOCIDA','MXN',10,0)"""))
        command.upgrade(cfg, "head")
        assert conn.scalar(text("""SELECT monto FROM gestion_interna.eventos_mp
                                   WHERE pago_externo='123456'""")) == 10
