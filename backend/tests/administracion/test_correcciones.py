from concurrent.futures import ThreadPoolExecutor

import pytest
from sqlalchemy import text

from app.modules.administracion import images
from app.modules.administracion.common import reserve_code

from .conftest import headers
from .test_workflows import HIRE, PRODUCT, blob, scalar


@pytest.mark.parametrize("identifier", [1, 9, 99, 999, 9999, 10000, 99999, 100000])
@pytest.mark.parametrize("employee", [False, True])
def test_code_width(factory, identifier, employee):
    with factory.begin() as db:
        sequence = "empleados_id_seq" if employee else "productos_id_seq"
        db.execute(
            text("SELECT setval(CAST(:s AS regclass),:id,false)"),
            {"s": sequence, "id": identifier},
        )
        actual, code = reserve_code(db, employee)
        assert actual == identifier
        assert code == ("EMP-" if employee else "PROD-") + str(identifier).zfill(5)


def test_transfer_and_photo_concurrency(api, factory, monkeypatch):
    from app.core.config import settings
    from app.modules.users.model import User

    with factory.begin() as db:
        second = User(
            nombre="Admin",
            apellido="Dos",
            email="admin2@example.org",
            username="admin2",
            rol_id=1,
            password_hash="!",
            activo=True,
        )
        db.add(second)
        db.flush()
        other = second.id
    result = api.post(
        "/administracion/productos",
        json=PRODUCT,
        headers=headers(key="alta-concurrencia"),
    ).json()
    initial = result["inventarios"]

    def transfer(args):
        i, actor = args
        return api.post(
            f"/inventario-operativo/{initial[i]['id']}/movimiento",
            headers=headers(actor, "traspaso-inverso"),
            json={
                "tipo": "traspaso",
                "sucursal_destino_id": initial[1 - i]["sucursal_id"],
                "cantidad": 3,
            },
        )

    with ThreadPoolExecutor(2) as pool:
        for r in pool.map(transfer, [(0, 1), (1, other)]):
            r.raise_for_status()
    for i in initial:
        assert (
            scalar(factory, "SELECT cantidad FROM inventarios WHERE id=:i", i=i["id"])
            == i["cantidad"]
        )
    monkeypatch.setattr(settings, "supabase_url", "https://simulado.example.org")
    monkeypatch.setattr(settings, "supabase_storage_key", "solo-pruebas")
    monkeypatch.setattr(images, "storage", lambda *args: None)
    product = result["producto"]["id"]

    def replace(actor):
        return api.put(
            f"/administracion/productos/{product}/imagen",
            headers=headers(actor, "foto-concurrente"),
            files={"archivo": ("foto.png", blob("PNG"), "image/png")},
        )

    with ThreadPoolExecutor(2) as pool:
        for r in pool.map(replace, [1, other]):
            r.raise_for_status()
    assert (
        scalar(
            factory,
            "SELECT count(*) FROM producto_imagenes WHERE producto_id=:i AND es_principal",
            i=product,
        )
        == 1
    )
    assert (
        scalar(
            factory,
            "SELECT count(*) FROM gestion_interna.objeto WHERE producto_id=:i AND estado='RETIRADO'",
            i=product,
        )
        == 1
    )


@pytest.mark.parametrize(
    "method,path",
    [
        ("post", "/administracion/productos"),
        ("post", "/administracion/productos/con-imagen"),
        ("put", "/administracion/productos/1/imagen"),
        ("delete", "/administracion/productos/1/imagenes/1"),
        ("post", "/empleados"),
        ("post", "/administradores"),
        ("put", "/administracion/identidad"),
        ("post", "/administracion/beneficios"),
        ("put", "/administracion/beneficios/1"),
    ],
)
def test_administrative_boundaries(api, method, path):
    for uid in (2, 3):
        assert (
            api.request(method, path, headers=headers(uid, "role-boundary")).status_code
            == 403
        )


def test_role_assignment_uses_confirmed_catalog(api, factory):
    from app.core.roles import RoleID, catalog_role_active

    response = api.post(
        "/empleados",
        headers=headers(key="catalogo-valido"),
        json={**HIRE, "email": "alta-catalogo@example.org"},
    )
    assert response.status_code in (200, 201), response.text
    with factory() as db:
        assert all(catalog_role_active(db, role) for role in RoleID)
        assert (
            db.scalar(
                text("""SELECT r.nombre FROM usuarios u JOIN roles r ON r.id=u.rol_id
                                WHERE u.id=:id"""),
                {"id": response.json()["usuario_id"]},
            )
            == "Empleado"
        )


@pytest.mark.parametrize("condition", ["ausente", "inactivo", "nombre_incompatible"])
def test_employee_role_anomaly_prevents_hire(factory, condition):
    from fastapi import HTTPException

    from app.core.auth import validate_active_role
    from app.core.roles import RoleID, catalog_role_active

    # Cada anomalía vive en una transacción privada. La FK del personal existente se conserva.
    with factory() as db:
        if condition == "ausente":
            # La FK sigue apuntando al catálogo original. El rollback restituye su nombre.
            db.execute(
                text("ALTER TABLE public.roles RENAME TO roles_fixture_original")
            )
            db.execute(
                text(
                    "CREATE TABLE public.roles (id bigint, nombre text, activo boolean)"
                )
            )
        elif condition == "inactivo":
            db.execute(text("UPDATE roles SET activo=false WHERE id=2"))
        else:
            db.execute(text("UPDATE roles SET nombre='Cliente' WHERE id=2"))
        assert catalog_role_active(db, RoleID.EMPLEADO) is not True
        with pytest.raises(HTTPException) as denied:
            validate_active_role(db, RoleID.EMPLEADO)
        assert denied.value.status_code == 403
        from app.modules.staff.schemas import EmployeeCreate
        from app.modules.staff.service import create
        from app.modules.users.model import User
        data = EmployeeCreate(**{**HIRE, "email": "rol-anomalo@example.org"})
        with pytest.raises(HTTPException) as unavailable:
            create(db, db.get(User, 1), RoleID.EMPLEADO, data)
        assert unavailable.value.status_code in {403,409,503}
        assert (
            db.scalar(
                text("SELECT count(*) FROM usuarios WHERE email=:email"),
                {"email": data.email},
            )
            == 0
        )


@pytest.mark.parametrize("active,name", [(False, "Administrador"), (True, "Empleado")])
def test_catalogo_impide_desactivar_o_renombrar_administrador(factory, active, name):
    from sqlalchemy.exc import IntegrityError

    with pytest.raises(IntegrityError, match="rol administrativo"), factory.begin() as db:
        db.execute(
            text("UPDATE roles SET activo=:active,nombre=:name WHERE id=1"),
            {"active": active, "name": name},
        )
    with factory() as db:
        assert db.execute(text("SELECT activo,nombre FROM roles WHERE id=1")).one() == (True, "Administrador")


def test_image_reencoding_removes_source_profile():
    from io import BytesIO

    from PIL import Image

    raw = BytesIO()
    Image.new("RGB", (2, 2)).save(raw, format="PNG", icc_profile=b"metadata-de-prueba")
    encoded, suffix, mime = images.validate_image(raw.getvalue(), "image/png")
    with Image.open(BytesIO(encoded)) as img:
        assert (img.format, img.size, suffix, mime) == ("WEBP", (2, 2), "webp", "image/webp")
        assert "icc_profile" not in img.info


@pytest.mark.parametrize("iat", [None, "123456789", True])
def test_jwt_requires_numeric_emission_time(iat):
    from app.core.jwt import TokenValidationError, verified_claims
    from tests.core.test_jwt import sign_token, valid_payload

    with pytest.raises(TokenValidationError):
        verified_claims(sign_token({**valid_payload(), "iat": iat}))
