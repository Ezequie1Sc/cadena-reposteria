"""Regresiones de activación, límite de intentos y sesiones personales."""

from datetime import datetime, timedelta, timezone

import pytest

from app.modules.auth.access_model import AccessCredential


@pytest.fixture
def alta(security_client, headers):
    r = security_client.post("/empleados", headers=headers(1), json={
        "username": "ana.caja", "nombre": "Ana", "apellido": "López",
        "puesto": "Caja", "sucursal_id": 1,
    })
    assert r.status_code == 201
    ficha = r.json()
    return ficha["usuario_id"], {
        "username": ficha["username"], "password": "Una frase personal de prueba",
        "codigo": ficha["activacion"]["codigo"],
    }


def test_credencial_expirada(security_client, security_db, alta):
    uid, body = alta
    cred = security_db.get(AccessCredential, uid)
    cred.vence = datetime.now(timezone.utc) - timedelta(seconds=1)
    security_db.commit()
    assert security_client.post("/auth/activar-cuenta", json=body).status_code == 400


def test_limite_intentos_y_proposito(security_client, security_db, alta):
    uid, body = alta
    assert security_client.post("/auth/restablecer-contrasena", json=body).status_code == 400
    for _ in range(5):
        assert security_client.post("/auth/activar-cuenta", json={**body, "codigo": "incorrecto"}).status_code == 400
    assert security_db.get(AccessCredential, uid).intentos == 5
    assert security_client.post("/auth/activar-cuenta", json=body).status_code == 400


def test_limite_identificador_inexistente(security_client):
    body = {"username": "sin.cuenta", "codigo": "incorrecto", "password": "Una frase personal de prueba"}
    for _ in range(10):
        assert security_client.post("/auth/activar-cuenta", json=body).status_code == 400
    r = security_client.post("/auth/activar-cuenta", json=body)
    assert r.status_code == 429
    assert int(r.headers["retry-after"]) > 0


def test_perfil_cambio_contrasena_y_cierre(security_client, alta):
    _, body = alta
    assert security_client.post("/auth/activar-cuenta", json=body).status_code == 204

    def ingresar(clave):
        login = security_client.post("/auth/login", json={"identifier": body["username"], "password": clave})
        assert login.status_code == 200
        assert login.json()["perfil"]["sucursal_id"] == 1
        return {"Authorization": "Bearer " + login.json()["access_token"]}

    anterior = ingresar(body["password"])
    assert security_client.patch("/auth/me", headers=anterior, json={"sucursal_id": 2}).status_code == 422
    assert security_client.patch("/auth/me", headers=anterior, json={"nombre": "Ana María"}).json()["nombre"] == "Ana María"
    nueva = "Otra frase personal de prueba"
    cambio = "/auth/cambiar-contrasena"
    assert security_client.post(cambio, headers=anterior, json={"password_actual": "incorrecta", "password": nueva}).status_code == 400
    assert security_client.post(cambio, headers=anterior, json={"password_actual": body["password"], "password": nueva}).status_code == 204
    assert security_client.get("/auth/me", headers=anterior).status_code == 401
    actual = ingresar(nueva)
    assert security_client.post("/auth/logout", headers=actual).status_code == 204
    assert security_client.get("/auth/me", headers=actual).status_code == 401
