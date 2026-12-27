"""Política de contraseñas por tipo de cuenta.

Clientes: 8-128 caracteres. Administradores, empleados y cualquier rol no
reconocido: 15-128. Ninguna política exige mayúsculas, números o símbolos y
todas rechazan contraseñas comunes.
"""

import re

import httpx
import pytest
from pydantic import TypeAdapter, ValidationError

from app.core.config import settings
from app.core.roles import RoleID
from app.modules.auth.identity import (
    CustomerNewPassword,
    NewPassword,
    password_min_length_for_role,
)

CURRENT = "AuditPassword2026!"
CHANGE = "/auth/cambiar-contrasena"
CUSTOMER_8 = "gatoazul"  # 8 caracteres, solo minúsculas.
STAFF_15 = "una frase larga"  # 15 caracteres, sin mayúsculas ni números.

customer_policy = TypeAdapter(CustomerNewPassword)
staff_policy = TypeAdapter(NewPassword)


@pytest.mark.parametrize("value", ["gatoazul", "mi pastel", "x" * 3 + "yz" * 60 + "abc"])
def test_customer_policy_accepts_8_to_128_without_composition_rules(value):
    assert customer_policy.validate_python(value) == value


@pytest.mark.parametrize(
    "value",
    ["gatoazu", "a" * 129, "12345678", "password", "password1", "aaaaaaaa", "qwerty123",
     "1234567890"],
)
def test_customer_policy_rejects_short_long_and_common(value):
    with pytest.raises(ValidationError):
        customer_policy.validate_python(value)


@pytest.mark.parametrize("value", [CUSTOMER_8, "catorce chars!"])
def test_staff_policy_keeps_15_minimum(value):
    with pytest.raises(ValidationError):
        staff_policy.validate_python(value)
    assert staff_policy.validate_python(STAFF_15) == STAFF_15


@pytest.mark.parametrize(
    ("rol_id", "expected"),
    [(RoleID.CLIENTE, 8), (RoleID.ADMINISTRADOR, 15), (RoleID.EMPLEADO, 15), (4, 15), (0, 15)],
)
def test_only_customer_role_gets_customer_minimum(rol_id, expected):
    assert password_min_length_for_role(rol_id) == expected


def test_customer_can_change_to_8_characters(security_client, headers):
    reply = security_client.post(
        CHANGE, headers=headers(3), json={"password_actual": CURRENT, "password": CUSTOMER_8}
    )
    assert reply.status_code == 204, reply.text


@pytest.mark.parametrize("uid", [1, 2, 5])  # administrador y empleados
def test_privileged_accounts_cannot_use_customer_minimum(security_client, headers, uid):
    reply = security_client.post(
        CHANGE, headers=headers(uid), json={"password_actual": CURRENT, "password": CUSTOMER_8}
    )
    assert reply.status_code == 422
    assert "15" in reply.text
    # Con 15 caracteres el cambio sí procede.
    ok = security_client.post(
        CHANGE, headers=headers(uid), json={"password_actual": CURRENT, "password": STAFF_15}
    )
    assert ok.status_code == 204, ok.text


def test_unknown_role_never_gets_customer_policy(security_client, headers):
    reply = security_client.post(
        CHANGE, headers=headers(6), json={"password_actual": CURRENT, "password": CUSTOMER_8}
    )
    assert reply.status_code in {403, 422}


def test_role_minimum_checked_before_current_password(security_client, headers):
    # Una contraseña corta se rechaza sin revelar si la actual era correcta.
    reply = security_client.post(
        CHANGE, headers=headers(1), json={"password_actual": "incorrecta", "password": CUSTOMER_8}
    )
    assert reply.status_code == 422


def test_staff_activation_and_reset_keep_15(security_client, headers):
    alta = security_client.post("/empleados", headers=headers(1), json={
        "username": "luis.caja", "nombre": "Luis", "apellido": "Paz",
        "puesto": "Caja", "sucursal_id": 1,
    })
    assert alta.status_code == 201
    ficha = alta.json()
    body = {"username": ficha["username"], "codigo": ficha["activacion"]["codigo"]}
    for route in ("/auth/activar-cuenta", "/auth/restablecer-contrasena"):
        reply = security_client.post(route, json={**body, "password": CUSTOMER_8})
        assert reply.status_code == 422
    assert security_client.post(
        "/auth/activar-cuenta", json={**body, "password": STAFF_15}
    ).status_code == 204


@pytest.fixture
def sent(monkeypatch):
    monkeypatch.setattr(settings, "app_env", "staging")
    monkeypatch.setattr(settings, "resend_api_key", "synthetic")
    monkeypatch.setattr(settings, "correo_remitente", "noreply@example.com")
    codes = []

    def send(url, **kwargs):
        codes.append(re.search(r"[0-9]{6}", kwargs["json"]["text"]).group())
        return httpx.Response(200, json={"id": "fake"})

    monkeypatch.setattr(httpx, "post", send)
    return codes


def test_customer_registration_and_recovery_accept_8(security_client, sent):
    client = security_client
    root = "/auth/clientes/"
    email = "ocho@example.com"
    assert client.post(root + "solicitar-codigo", json={"email": email, "proposito": "registro"}).status_code == 202
    proof = client.post(root + "verificar-correo", json={"email": email, "codigo": sent[-1]})
    assert proof.status_code == 200, proof.text
    user = dict(nombre="Ana", apellido="Paz", email=email, password="gatoazu", **proof.json())
    assert client.post("/auth/register", json=user).status_code == 422
    user["password"] = CUSTOMER_8
    assert client.post("/auth/register", json=user).status_code == 201

    assert client.post(root + "solicitar-codigo", json={"email": "user3@example.com", "proposito": "recuperacion"}).status_code == 202
    reset = {"email": "user3@example.com", "codigo": sent[-1]}
    assert client.post(root + "restablecer-contrasena", json={**reset, "password": "gatoazu"}).status_code == 422
    assert client.post(root + "restablecer-contrasena", json={**reset, "password": "mi pastel"}).status_code == 204
