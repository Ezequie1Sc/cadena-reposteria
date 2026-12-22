"""Expiración por lotes. Ejecutar con las credenciales de servidor de la API."""

import argparse
import json
import os
import re
from sqlalchemy.engine import make_url
from sqlalchemy import func, select
from app.core.config import settings
from app.modules.sales.model import Sale
from app.db.session import SessionLocal
from app.core.roles import RoleID, catalog_role_active
from app.modules.users.model import User
from app.modules.sales.service import expire_sales
import app.db.models
from app.modules.mobile import model


def staging_database(url, project):
    """Comparar el destino con una referencia independiente de la URL de conexión."""
    if not re.fullmatch(r"[a-z0-9]{20}", project):
        return False
    target = make_url(url)
    if target.get_backend_name() != "postgresql" or set(target.query) - {"sslmode"}:
        return False
    if target.host == f"db.{project}.supabase.co":
        return True
    return bool(re.fullmatch(r"[a-z0-9-]+[.]pooler[.]supabase[.]com", target.host or "")
                and (target.username or "").endswith("." + project))


def _sweep(db, after_id, limit):
    # Un límite superior fijo evita perseguir ventas nuevas durante el barrido.
    high = db.scalar(select(func.max(Sale.id))) or 0
    totals = dict(revisadas=0, canceladas=0, diferidas=0, errores=0)
    while after_id < high:
        page = expire_sales(db, None, limit, after_id=after_id, through_id=high)
        totals["revisadas"] += page["revisadas"]
        totals["canceladas"] += len(page["ventas_canceladas"])
        totals["diferidas"] += len(page["diferidas"])
        totals["errores"] += page["errores"]
        print(json.dumps({"event": "expiration_batch", **page}), flush=True)
        if page["revisadas"] < limit:
            break
        after_id = page["ultimo_id"]
    print(json.dumps({"event": "expiration_complete", **totals}), flush=True)
    return totals


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--admin-id", type=int)
    parser.add_argument(
        "--limit", type=int, choices=range(1, 101), default=100, metavar="1..100"
    )
    parser.add_argument("--scheduled-after-id", type=int)
    args = parser.parse_args()
    project = os.environ.get("EXPIRATION_STAGING_PROJECT_REF", "")
    if args.scheduled_after_id is None and (
        "EXPIRATION_AFTER_ID" in os.environ or "EXPIRATION_STAGING_PROJECT_REF" in os.environ
    ):
        parser.error("Falta --scheduled-after-id para la ejecución programada")
    if args.scheduled_after_id is not None:
        if args.admin_id is not None or args.scheduled_after_id < 0:
            parser.error("Barrido programado requiere corte no negativo y actor de sistema")
        if settings.app_env != "staging" or settings.mercado_pago_environment != "test":
            parser.error("Barrido programado habilitado solo en staging con Mercado Pago test")
        if not staging_database(settings.database_url, project):
            parser.error("La conexión no coincide con el proyecto autorizado de Staging")
        with SessionLocal() as db:
            result = _sweep(db, args.scheduled_after_id, args.limit)
            raise SystemExit(1 if result["errores"] else 0)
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
