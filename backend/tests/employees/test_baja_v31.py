from tests.security.conftest import headers, security_client, security_db, test_hash


def test_suspension_pending_baja_and_permissions(security_client, headers):
    c = security_client
    body = dict(
        username="rosa.caja",
        nombre="Rosa",
        apellido="Luna",
        puesto="Caja",
        sucursal_id=1,
        permisos=["repartir"],
    )
    assert (
        c.post(
            "/empleados",
            headers=headers(1),
            json={k: v for k, v in body.items() if k != "username"},
        ).status_code
        == 422
    )
    account = c.post("/empleados", headers=headers(1), json=body).json()
    assert account["permisos"] == ["repartir"] and not account["email"]
    path = f"/empleados/{account['empleado_id']}"
    cred = dict(
        username=body["username"],
        codigo=account["activacion"]["codigo"],
        password="Una frase personal segura",
    )
    assert (
        c.post(path + "/suspender", headers=headers(1)).json()["estado"] == "SUSPENDIDO"
    )
    assert c.post("/auth/activar-cuenta", json=cred).status_code == 400
    assert (
        c.post(path + "/reactivar", headers=headers(1)).json()["estado"]
        == "PENDIENTE_ACTIVACION"
    )
    cred["codigo"] = c.post(path + "/codigo-activacion", headers=headers(1)).json()[
        "activacion"
    ]["codigo"]
    assert c.post("/auth/activar-cuenta", json=cred).status_code == 204
    normal = {
        "Authorization": "Bearer "
        + c.post(
            "/auth/login",
            json={"identifier": body["username"], "password": cred["password"]},
        ).json()["access_token"]
    }
    for url in ["/pedidos", "/ventas", "/pos/cajas", "/empleados"]:
        assert c.get(url, headers=normal).status_code == 403
    assert c.get("/reparto/asignadas", headers=normal).json() == []
    assert c.post(path + "/baja", headers=headers(1)).json()["estado"] == "BAJA"
    assert c.get("/auth/me", headers=normal).status_code == 401
    assert c.post(path + "/reactivar", headers=headers(1)).status_code == 409
    assert c.post("/auth/completar-activacion", json={}).status_code == 404
