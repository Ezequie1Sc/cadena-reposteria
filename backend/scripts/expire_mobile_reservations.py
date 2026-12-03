"""Expiración por lotes. Ejecutar con las credenciales de servidor de la API."""

import argparse
from app.db.session import SessionLocal
from app.core.roles import RoleID, catalog_role_active
from app.modules.users.model import User
from app.modules.sales.service import expire_sales
import app.db.models
from app.modules.mobile import model


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--admin-id", type=int)
    parser.add_argument(
        "--limit", type=int, choices=range(1, 101), default=100, metavar="1..100"
    )
    args = parser.parse_args()
    with SessionLocal() as db:
        if args.admin_id is None:
            print(expire_sales(db, None, limit=args.limit))
            return
        actor = db.get(User, args.admin_id)
        if (
            not actor
            or not actor.activo
            or actor.rol_id != RoleID.ADMINISTRADOR
            or not catalog_role_active(db, actor.rol_id)
        ):
            raise SystemExit("Se requiere una cuenta administrativa activa")
        print(expire_sales(db, actor, limit=args.limit))


if __name__ == "__main__":
    main()
