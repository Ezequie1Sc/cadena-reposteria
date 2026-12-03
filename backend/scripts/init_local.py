"""Instala en una base PostgreSQL local vacía, en una única transacción."""

from pathlib import Path
from alembic import command
from alembic.config import Config
from sqlalchemy import create_engine, text
from sqlalchemy.engine import make_url
from app.core.config import settings
from scripts.init_payment_methods import initialize

ROOT = Path(__file__).resolve().parents[1]


def install(url):
    url = make_url(url)
    if url.get_backend_name() != "postgresql" or url.host not in {
        "localhost",
        "127.0.0.1",
        "::1",
    }:
        raise ValueError("Se requiere PostgreSQL local")
    engine = create_engine(url, hide_parameters=True)
    try:
        with engine.begin() as c:
            c.exec_driver_sql("SET LOCAL search_path TO public")
            c.exec_driver_sql("SELECT pg_advisory_xact_lock(18765249,32)")
            if c.scalar(
                text(
                    "SELECT EXISTS(SELECT FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN ('public','gestion_interna'))"
                )
            ):
                raise ValueError("Se requiere una base vacía")
            c.exec_driver_sql(
                (ROOT / "scripts/fresh_baseline.sql").read_text(encoding="utf-8")
            )
            config = Config(str(ROOT / "alembic.ini"))
            config.attributes["connection"] = c
            command.upgrade(config, "head")
            initialize(c)
    finally:
        engine.dispose()


if __name__ == "__main__":
    install(settings.migration_database_url or settings.database_url)
