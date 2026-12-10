"""Conciliar un intento individual con lecturas oficiales del proveedor."""
import argparse

from fastapi import HTTPException
from sqlalchemy.exc import NoResultFound

import app.db.models
from app.db.session import SessionLocal
from app.modules.payments.checkout import overview, reconcile_attempt


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pago-id", required=True, type=int)
    args = parser.parse_args()
    if args.pago_id < 1:
        parser.error("pago-id debe ser positivo")
    with SessionLocal() as db:
        try:
            reconcile_attempt(db, args.pago_id)
        except HTTPException as exc:
            raise SystemExit(f"Conciliación pendiente (HTTP {exc.status_code})") from None
        except NoResultFound:
            raise SystemExit("Intento de Mercado Pago no encontrado") from None
        result = overview(db, args.pago_id)
        print(f"pago_id={args.pago_id} estado={result['estado']} accion={result['accion']}")


if __name__ == "__main__":
    main()
