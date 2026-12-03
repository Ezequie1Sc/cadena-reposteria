"""Flujos HTTP v2 sobre la aplicación real y una base PostgreSQL migrada."""

from concurrent.futures import ThreadPoolExecutor

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import text

from app.api.routes.auth import get_rate_limit_session_factory
from app.core.security import hash_password
from app.db.session import get_db
from app.main import app


PASSWORD = "DulcePruebaLocal17!"
NEW_PASSWORD = "NuevoAccesoLocal29!"


@pytest.fixture
def client(factory, monkeypatch):
    def session():
        with factory() as db:
            yield db

    monkeypatch.setitem(app.dependency_overrides, get_db, session)
    monkeypatch.setitem(
        app.dependency_overrides, get_rate_limit_session_factory, lambda: factory
    )
    with TestClient(app) as client:
        yield client


def login(client, identifier, password=PASSWORD, field="identifier"):
    response = client.post(
        "/auth/login", json={field: identifier, "password": password}
    )
    response.raise_for_status()
    return {"Authorization": "Bearer " + response.json()["access_token"]}


def administrator(client, factory):
    with factory.begin() as db:
        db.execute(
            text("UPDATE usuarios SET password_hash=:hash WHERE id=1"),
            {"hash": hash_password(PASSWORD)},
        )
    return login(client, "admin@example.org", field="email")


def create_account(client, auth, path, username):
    payload = {"nombre": "María", "apellido": "García", "username": username}
    if path == "/empleados":
        payload.update(puesto="Caja", sucursal_id=1, permisos=["vender", "operar_caja"])
    response = client.post(path, json=payload, headers=auth)
    assert response.status_code == 201, response.text
    assert response.headers["cache-control"] == "no-store"
    assert response.json()["email"] is None
    return response.json()


def consume(client, username, code, password=PASSWORD, path="/auth/activar-cuenta"):
    return client.post(
        path, json={"username": username, "codigo": code, "password": password}
    )


def test_flujo_presencial_entre_dos_administradores_y_caja(client, factory):
    first = administrator(client, factory)
    admin = create_account(client, first, "/administradores", "jefatura.sur")
    assert admin["empleado_id"] is None and admin["sucursal_id"] is None
    assert (
        consume(client, admin["username"], admin["activacion"]["codigo"]).status_code
        == 204
    )
    second = login(client, "JEFATURA.SUR")
    emp = create_account(client, second, "/empleados", "caja.turno1")
    path = f"/empleados/{emp['empleado_id']}"
    code = emp["activacion"]["codigo"]
    assert code not in client.get(path, headers=first).text
    assert (
        client.post(
            "/auth/login", json={"identifier": emp["username"], "password": PASSWORD}
        ).status_code
        == 401
    )
    assert consume(client, emp["username"], code).status_code == 204
    assert consume(client, emp["username"], code).status_code == 400
    cashier = login(client, emp["username"])
    identity = client.get("/auth/me", headers=cashier).json()
    assert (
        identity["sucursal_id"] == 1
        and identity["numero_empleado"] == emp["numero_empleado"]
    )
    assert client.get("/inventarios?sucursal_id=1", headers=cashier).status_code == 200
    assert client.get("/inventarios?sucursal_id=2", headers=cashier).status_code == 403
    assert client.post(path + "/suspender", headers=second).is_success
    assert client.get("/auth/me", headers=cashier).status_code == 401
    assert client.post(path + "/reactivar", headers=second).is_success
    assert client.get("/auth/me", headers=cashier).status_code == 401
    previous = login(client, emp["username"])
    reset = client.post(path + "/restablecer-acceso", headers=second)
    reset.raise_for_status()
    recovery = reset.json()["restablecimiento"]["codigo"]
    assert (
        consume(
            client,
            emp["username"],
            recovery,
            NEW_PASSWORD,
            "/auth/restablecer-contrasena",
        ).status_code
        == 204
    )
    assert client.get("/auth/me", headers=previous).status_code == 401
    assert client.get(
        "/auth/me", headers=login(client, emp["username"], NEW_PASSWORD)
    ).is_success
    assert (
        consume(
            client,
            emp["username"],
            recovery,
            NEW_PASSWORD,
            "/auth/restablecer-contrasena",
        ).status_code
        == 400
    )
    with factory() as db:
        assert db.scalar(text("SELECT count(*) FROM gestion_interna.expediente")) == 0
        assert db.scalar(text("SELECT count(*) FROM gestion_interna.correo")) == 0


def test_activation_concurrente_consumo_unico_y_rotacion(client, factory):
    admin = administrator(client, factory)
    user = create_account(client, admin, "/empleados", "caja.simultanea")
    path = f"/empleados/{user['empleado_id']}/codigo-activacion"
    previous = user["activacion"]["codigo"]
    regenerated = client.post(path, headers=admin)
    regenerated.raise_for_status()
    current = regenerated.json()["activacion"]["codigo"]
    assert consume(client, user["username"], previous).status_code == 400
    with ThreadPoolExecutor(2) as pool:
        results = list(
            pool.map(
                lambda _: consume(client, user["username"], current).status_code,
                range(2),
            )
        )
    assert sorted(results) == [204, 400]


@pytest.mark.parametrize(
    "method,path",
    [
        ("POST", "/administracion/empleados"),
        ("POST", "/incorporacion/codigo"),
        ("POST", "/incorporacion/verificar"),
        ("POST", "/incorporacion/solicitud"),
        ("POST", "/administracion/solicitudes/1/decision"),
        ("GET", "/administracion/solicitudes/1/historial"),
        ("POST", "/administracion/importaciones/vista-previa"),
        ("POST", "/administracion/importaciones/1/confirmar"),
    ],
)
def test_incorporacion_historica_fuera_de_la_api(method, path):
    with TestClient(app) as c:
        assert c.request(method, path).status_code == 404
