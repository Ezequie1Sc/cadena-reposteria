"""Disposable import check. No credentials, database connections or ASGI lifespan."""
import os
import sys


def deny(event, args):
    if event in {"socket.connect", "socket.getaddrinfo", "socket.sendto", "socket.bind",
                 "subprocess.Popen", "os.system", "os.fork", "os.posix_spawn"}:
        os._exit(67)


def refuse(*args, **kwargs):
    os._exit(68)


def main():
    sys.addaudithook(deny)
    import secrets
    import threading

    if not sys.flags.isolated or not sys.dont_write_bytecode or os.path.exists(".env"):
        sys.exit(66)
    for name in list(os.environ):
        if name.upper() not in {"SYSTEMROOT", "WINDIR", "TEMP", "TMP", "LANG"}:
            del os.environ[name]
    os.environ.update(
        APP_ENV="staging", DATABASE_URL="postgresql+psycopg://synthetic:synthetic@127.0.0.1:1/unavailable",
        JWT_SECRET_KEY=secrets.token_urlsafe(48), DEBUG="false", DOCS_ENABLED="false",
        MERCADO_PAGO_ENABLED="false", MERCADO_PAGO_NATIVE_PAYMENTS_ENABLED="false",
        MERCADO_PAGO_SAVED_CARDS_ENABLED="false", MERCADO_PAGO_ENVIRONMENT="test",
        MERCADO_PAGO_NATIVE_QA_RESTRICTED="true",
    )
    threading.Thread.start = refuse
    import psycopg

    psycopg.connect = psycopg.Connection.connect = refuse
    sys.path.insert(0, os.getcwd())
    from app.main import app
    from app.core.config import settings
    from app.modules.payments.three_ds import MOBILE_VALIDATED

    if (app.version != "3.6.5" or MOBILE_VALIDATED or settings.app_env != "staging"
            or settings.native_payments_available or settings.saved_cards_available
            or settings.mercado_pago_enabled):
        sys.exit(69)
    print("V3.6.5")


if __name__ == "__main__":
    main()
