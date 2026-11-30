"""Contratos HTTP de personal contra la aplicación y la base SQLite efímera."""

from datetime import datetime, timedelta, timezone

import jwt
import pytest
from sqlalchemy import func, select

from app.core.config import settings
from app.modules.auth.access_model import AccessAudit, AccessCredential
from app.modules.branches.model import Branch
from app.modules.employees.model import Employee
from app.modules.users.model import User
from tests.security.conftest import headers, security_client, security_db, test_hash  # noqa: F401


def payload(path):
    data = {"nombre": "María", "apellidos": "Pérez", "username": "  Maria.Perez  "}
    if path == "/empleados":
        data.update(puesto="Caja", sucursal_id=1)
    return data


@pytest.mark.parametrize(
    "path,role", [("/empleados", "EMPLEADO"), ("/administradores", "ADMINISTRADOR")]
)
def test_registration_and_code_rotation(
    security_client, security_db, headers, path, role
):
    admin = headers(1)
    response = security_client.post(path, headers=admin, json=payload(path))
    assert response.status_code == 201, response.text
    assert response.headers["cache-control"] == "no-store"
    account = response.json()
    assert account["rol"] == role
    assert account["estado"] == "PENDIENTE_ACTIVACION"
    assert account["email"] is None
    assert account["username"] == "maria.perez"
    user_id = account["usuario_id"]
    user = security_db.get(User, user_id)
    assert user.password_hash is None and not user.activo
    if path == "/empleados":
        identifier = account["empleado_id"]
        assert account["numero_empleado"] == f"EMP-{identifier:05d}"
        assert not security_db.get(Employee, identifier).activo
    else:
        identifier = user_id
        assert account["empleado_id"] is account["sucursal_id"] is None
        assert (
            security_db.scalar(select(Employee).where(Employee.usuario_id == user_id))
            is None
        )

    detail = f"{path}/{identifier}"
    first_code = account["activacion"]["codigo"]
    stored = security_db.get(AccessCredential, user_id)
    assert stored.codigo_hash != first_code
    assert first_code not in security_client.get(detail, headers=admin).text
    listing = security_client.get(
        path,
        params={"estado": "PENDIENTE_ACTIVACION", "busqueda": "maria.per"},
        headers=admin,
    )
    assert listing.json()["total"] == 1
    assert listing.json()["items"][0]["usuario_id"] == user_id
    assert first_code not in listing.text
    assert security_client.post(detail + "/reactivar", headers=admin).status_code == 409
    rotated = security_client.post(detail + "/codigo-activacion", headers=admin)
    assert rotated.status_code == 200, rotated.text
    assert rotated.headers["cache-control"] == "no-store"
    next_code = rotated.json()["activacion"]["codigo"]
    assert first_code != next_code
    credentials = {
        "username": "MARIA.PEREZ",
        "password": "Mi frase elegida para pruebas",
    }
    activate = "/auth/activar-cuenta"
    assert (
        security_client.post(
            activate, json={**credentials, "codigo": first_code}
        ).status_code
        == 400
    )
    assert (
        security_client.post(
            activate, json={**credentials, "codigo": next_code}
        ).status_code
        == 204
    )
    assert (
        security_client.post(
            activate, json={**credentials, "codigo": next_code}
        ).status_code
        == 400
    )
    assert security_client.get(detail, headers=admin).json()["estado"] == "ACTIVO"
    assert (
        security_client.post(detail + "/codigo-activacion", headers=admin).status_code
        == 409
    )
    actions = security_db.scalars(
        select(AccessAudit.accion).where(AccessAudit.usuario_id == user_id)
    ).all()
    assert f"ALTA_{role}" in actions
    assert "CUENTA_ACTIVADA" in actions
    assert all(first_code not in a and next_code not in a for a in actions)


@pytest.mark.parametrize(
    "field,value",
    [
        ("rol_id", 1),
        ("usuario_id", 2),
        ("numero_empleado", "EMP-00001"),
        ("activo", True),
        ("password", "Mi frase elegida para pruebas"),
        ("username", "personal@prueba.com"),
        ("username", " "),
        ("sucursal_id", None),
        ("email", ""),
        ("nombre", " "),
    ],
)
def test_employee_creation_rejects_invalid_data(security_client, headers, field, value):
    data = {**payload("/empleados"), field: value}
    assert (
        security_client.post("/empleados", headers=headers(1), json=data).status_code
        == 422
    )


def test_conflict_does_not_leave_partial_accounts(
    security_client, security_db, headers
):
    api = security_client
    admin = headers(1)
    data = payload("/empleados")
    admin_data = payload("/administradores")
    assert (
        api.post("/administradores", headers=admin, json=admin_data).status_code == 201
    )
    for model in (User, Employee, AccessCredential, AccessAudit):
        before = security_db.scalar(select(func.count()).select_from(model))
        assert (
            api.post(
                "/empleados", headers=admin, json={**data, "username": "maria.PEREZ"}
            ).status_code
            == 409
        )
        assert security_db.scalar(select(func.count()).select_from(model)) == before
    security_db.get(Branch, 2).activo = False
    security_db.commit()
    for branch_id in (2, 999):
        bad = {**data, "username": "cajera.sur", "sucursal_id": branch_id}
        assert api.post("/empleados", headers=admin, json=bad).status_code == 422
        assert (
            security_db.scalar(select(User).where(User.username == "cajera.sur"))
            is None
        )


def test_transfer_changes_access_and_preserves_number(
    security_client, security_db, headers
):
    admin = headers(1)
    caja = headers(2)
    previous = security_client.get("/empleados/1", headers=admin).json()
    changed = security_client.patch(
        "/empleados/1", headers=admin, json={"puesto": "Mostrador", "sucursal_id": 2}
    )
    assert changed.status_code == 200, changed.text
    assert changed.json()["numero_empleado"] == previous["numero_empleado"]
    assert changed.json()["puesto"] == "Mostrador"
    assert security_client.get("/auth/me", headers=caja).status_code == 401
    for protected in ("rol_id", "activo", "numero_empleado", "usuario_id", "username"):
        assert (
            security_client.patch(
                "/empleados/1", headers=admin, json={protected: 1}
            ).status_code
            == 422
        )
    assert security_db.get(Employee, 1).sucursal_id == 2
    assert (
        security_client.get(
            "/empleados",
            headers=admin,
            params={"sucursal_id": 2, "busqueda": previous["numero_empleado"]},
        ).json()["total"]
        == 1
    )
    assert (
        security_client.get(
            "/empleados",
            headers=admin,
            params={"sucursal_id": 1, "busqueda": previous["numero_empleado"]},
        ).json()["total"]
        == 0
    )


@pytest.mark.parametrize("suffix", ["suspender", "restablecer-acceso"])
def test_self_lockout_and_reset_blocked(security_client, security_db, headers, suffix):
    assert (
        security_client.post(
            "/administradores/1/" + suffix, headers=headers(1)
        ).status_code
        == 409
    )
    assert security_db.get(User, 1).activo
    assert security_db.get(AccessCredential, 1) is None


def test_sensitive_writes_require_recent_login(security_client):
    old = datetime.now(timezone.utc) - timedelta(minutes=6)
    token = jwt.encode(
        {
            "sub": "1",
            "type": "access",
            "ver": 0,
            "iat": old,
            "nbf": old,
            "exp": old + timedelta(minutes=30),
        },
        settings.jwt_secret_key,
        algorithm=settings.jwt_algorithm,
    )
    authorization = {"Authorization": f"Bearer {token}"}
    assert security_client.get("/empleados/1", headers=authorization).status_code == 200
    for path in ("/empleados", "/administradores"):
        assert (
            security_client.post(
                path, headers=authorization, json=payload(path)
            ).status_code
            == 403
        )
        assert (
            security_client.post(
                path + "/1/restablecer-acceso", headers=authorization
            ).status_code
            == 403
        )


@pytest.mark.parametrize("path", ["/empleados/999", "/administradores/999"])
def test_unknown_account(security_client, headers, path):
    assert security_client.get(path, headers=headers(1)).status_code == 404
    assert (
        security_client.patch(
            path, headers=headers(1), json={"nombre": "Luisa"}
        ).status_code
        == 404
    )


def test_retired_employee_mutations_unavailable(security_client, headers):
    assert security_client.delete("/empleados/1", headers=headers(1)).status_code == 405
    assert (
        security_client.patch(
            "/empleados/1/reactivar", headers=headers(1), json={}
        ).status_code
        == 405
    )
