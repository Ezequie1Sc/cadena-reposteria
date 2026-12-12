from uuid import uuid4
from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, text
from sqlalchemy.orm import sessionmaker
from app.api.routes.auth import get_rate_limit_session_factory
from app.core.config import settings
from app.core.security import hash_password
from app.db.session import get_db
from scripts.init_local import install
from scripts.init_payment_methods import initialize
from .test_acceso_presencial import PASSWORD, login, create_account, consume


def test_instalacion_y_venta_completa(factory, monkeypatch):
    from app.modules.administracion.catalog import router as catalog
    from app.main import app

    owner = factory.kw["bind"].url
    name = "dg_nueva_" + uuid4().hex
    control = create_engine(owner, isolation_level="AUTOCOMMIT")
    engine = create_engine(owner.set(database=name))
    with control.begin() as c:
        c.exec_driver_sql(f"CREATE DATABASE {name}")
    try:
        install(engine.url)
        sessions = sessionmaker(engine)
        with sessions.begin() as db:
            assert (
                db.scalar(text("SELECT version_num FROM alembic_version"))
                == "d36000200001"
            )
            assert not db.scalar(
                text(
                    "SELECT has_schema_privilege('pg_read_all_stats','gestion_interna','USAGE')"
                )
            )
            db.execute(
                text(
                    "INSERT INTO usuarios(rol_id,nombre,apellido,username,password_hash) VALUES(1,'Admin','Local','admin.local',:pw)"
                ),
                {"pw": hash_password(PASSWORD)},
            )
            for code in ("CENTRO", "NORTE"):
                db.execute(
                    text(
                        "INSERT INTO sucursales(codigo,nombre,direccion,ciudad,estado) VALUES(:c,:c,'Prueba','Campeche','Campeche')"
                    ),
                    {"c": code},
                )
            db.execute(text("INSERT INTO categorias(nombre) VALUES('Pastel')"))
            db.execute(
                text("UPDATE metodos_pago SET activo=false WHERE codigo='TARJETA'")
            )
            initialize(db)
            assert not db.scalar(
                text("SELECT activo FROM metodos_pago WHERE codigo='TARJETA'")
            )

        def session():
            with sessions() as db:
                yield db

        instance = FastAPI()
        instance.include_router(app.router)
        instance.include_router(catalog)
        instance.dependency_overrides[get_db] = session
        instance.dependency_overrides[get_rate_limit_session_factory] = lambda: sessions
        monkeypatch.setattr(settings, "administracion_habilitada", True)
        with TestClient(instance) as c:
            admin = login(c, "admin.local")
            emp = create_account(c, admin, "/empleados", "caja.local")
            assert consume(c, emp["username"], emp["activacion"]["codigo"]).is_success
            cashier = login(c, emp["username"])
            assert "vender" in c.get("/auth/me", headers=cashier).json()["permisos"]
            r = c.post(
                "/administracion/productos",
                headers={**admin, "Idempotency-Key": "producto-prueba"},
                json={
                    "nombre": "Pastel",
                    "precio": 250,
                    "categoria_id": 1,
                    "inventarios": [
                        {
                            "sucursal_id": 1,
                            "existencias_iniciales": 20,
                            "stock_minimo": 1,
                        }
                    ],
                },
            )
            assert r.status_code == 201, r.text
            product = r.json()["producto"]
            assert product["sku"].startswith("PROD-")
            box = c.post(
                "/pos/cajas",
                headers=admin,
                json={"sucursal_id": 1, "nombre": "Mostrador"},
            ).json()["id"]

            def stock():
                return c.get("/pos/catalogo", headers=cashier).json()[0]["cantidad"]

            assert (
                stock() == 20
                and c.get("/pos/catalogo?sucursal_id=2", headers=cashier).status_code
                == 403
            )
            sid = c.post(
                "/pos/sesiones", headers=cashier, json={"caja_id": box, "fondo": 1000}
            ).json()["id"]

            def charge(key, **method):
                return c.post(
                    "/pos/checkout",
                    headers={**cashier, "Idempotency-Key": key},
                    json={
                        "sesion_id": sid,
                        "compra": {
                            "productos": [{"producto_id": product["id"], "cantidad": 1}]
                        },
                        **method,
                    },
                )

            assert (
                charge(
                    "tarjeta-inactiva",
                    metodo="TARJETA",
                    referencia="Terminal local",
                    verificado=True,
                ).status_code
                == 409
                and stock() == 20
            )
            cash = {"metodo": "EFECTIVO", "efectivo_recibido": 500}
            first = charge("primera-compra", **cash).json()
            assert first["cambio"] == "250.00" and stock() == 19
            assert (
                charge("primera-compra", **cash).json()["id"] == first["id"]
                and stock() == 19
            )
            url = f"/pos/sesiones/{sid}"
            assert (
                c.get(url + "/arqueo", headers=cashier).json()["esperado"] == "1250.00"
            )
            assert (
                charge("segunda-compra", **cash).json()["id"] != first["id"]
                and stock() == 18
            )
            assert len(c.get(url + "/movimientos", headers=cashier).json()) == 2
            assert (
                c.post(url + "/cerrar", headers=cashier, json={"contado": 1500}).json()[
                    "diferencia"
                ]
                == "0.00"
            )
            assert (
                c.get("/reportes/canales", headers=admin).json()["FISICA"]["neto"]
                == "500.00"
            )
    finally:
        engine.dispose()
        with control.begin() as c:
            c.exec_driver_sql(f"DROP DATABASE {name}")
        control.dispose()
