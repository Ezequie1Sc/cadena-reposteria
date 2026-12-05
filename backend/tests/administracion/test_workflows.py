import io
import json
from concurrent.futures import ThreadPoolExecutor

import httpx
import pytest
from PIL import Image
from sqlalchemy import text

from app.core.config import settings
from app.modules.administracion import images

from .conftest import headers

PRODUCT = {
    "nombre": "Concha",
    "categoria_id": 1,
    "precio": "12.50",
    "inventarios": [
        {"sucursal_id": 1, "existencias_iniciales": 50, "stock_minimo": 15},
        {"sucursal_id": 2, "existencias_iniciales": 80, "stock_minimo": 80},
    ],
}
HIRE = {
    "nombre": "Test",
    "apellido": "Alta",
    "username": "alta.caja",
    "puesto": "Caja",
    "sucursal_id": 1,
}


def scalar(factory, s, **params):
    with factory() as db:
        return db.execute(text(s), params).scalar_one()


def test_catalog_atomic_replay_and_roles(api, factory):
    path = "/administracion/productos"
    assert api.post(path, json=PRODUCT).status_code == 401
    assert (
        api.post(path, headers=headers(2, "employee-key"), json=PRODUCT).status_code
        == 403
    )
    count = scalar(factory, "select count(*) from productos")
    bad = {
        **PRODUCT,
        "inventarios": [
            *PRODUCT["inventarios"],
            {"sucursal_id": 999, "existencias_iniciales": 1, "stock_minimo": 0},
        ],
    }
    assert (
        api.post(path, headers=headers(key="rollback-key"), json=bad).status_code == 422
    )
    assert scalar(factory, "select count(*) from productos") == count

    def post(key):
        r = api.post(path, json=PRODUCT, headers=headers(key=key))
        assert r.status_code == 201, r.text
        return r.json()

    with ThreadPoolExecutor(2) as pool:
        a, b = pool.map(post, ["same-product-key"] * 2)
    assert a == b
    product = a["producto"]
    assert product["sku"] == f"PROD-{product['id']:05d}"
    assert [i["cantidad"] for i in a["inventarios"]] == [50, 80]
    inv = a["inventarios"][1]["id"]
    assert (
        api.post(
            f"/inventario-operativo/{inv}/movimiento",
            headers=headers(2, "branch-key"),
            json={"tipo": "entrada", "cantidad": 10},
        ).status_code
        == 403
    )
    for _ in range(2):
        r = api.post(
            f"/inventario-operativo/{inv}/movimiento",
            headers=headers(key="entry-key"),
            json={"tipo": "entrada", "cantidad": 10},
        )
        assert r.status_code == 200, r.text
    assert (
        scalar(factory, "select cantidad from inventarios where id=:id", id=inv) == 90
    )
    assert (
        api.patch(
            "/productos/" + str(product["id"]), headers=headers(), json={"sku": "x"}
        ).status_code
        == 409
    )
    assert (
        api.post(
            path,
            headers=headers(key="same-product-key"),
            json={**PRODUCT, "nombre": "Otro"},
        ).status_code
        == 409
    )


def blob(fmt):
    stream = io.BytesIO()
    Image.new("RGB", (10, 10)).save(stream, format=fmt)
    return stream.getvalue()


@pytest.mark.parametrize(
    "fmt,mime", [("JPEG", "image/jpeg"), ("PNG", "image/png"), ("WEBP", "image/webp")]
)
def test_image_validation(fmt, mime):
    data = blob(fmt)
    assert images.validate_image(data, mime)[2] == "image/webp"
    with pytest.raises(Exception) as error:
        images.validate_image(data, "application/pdf")
    assert error.value.status_code == 415
    assert (
        images.validate_image(data + b" " * (images.MAX_BYTES - len(data)), mime)[2]
        == "image/webp"
    )
    with pytest.raises(Exception) as error:
        images.validate_image(data + b" " * images.MAX_BYTES, mime)
    assert error.value.status_code == 413


def test_image_lifecycle(api, factory, monkeypatch):
    monkeypatch.setattr(settings, "supabase_url", "https://storage.example.org")
    monkeypatch.setattr(settings, "supabase_storage_key", "test-only")
    objects = {}

    def storage(method, key, content=None, mime=None):
        if method == "POST":
            objects[key] = content
        else:
            objects.pop(key, None)

    monkeypatch.setattr(images, "storage", storage)
    files = {"archivo": ("foto.png", blob("PNG"), "image/png")}
    result = api.post(
        "/administracion/productos/con-imagen",
        data={"datos": json.dumps(PRODUCT)},
        files=files,
        headers=headers(key="multipart-key"),
    )
    assert result.status_code == 201, result.text
    prod = result.json()["producto_id"]
    path = f"/administracion/productos/{prod}/imagen"
    assert (
        api.put(path, files=files, headers=headers(2, "unauthorised")).status_code
        == 403
    )
    result = api.put(path, files=files, headers=headers(key="replace-key"))
    assert result.status_code == 200, result.text
    image_id = result.json()["imagen_id"]
    assert (
        api.delete(
            f"/administracion/productos/{prod + 100}/imagenes/{image_id}",
            headers=headers(),
        ).status_code
        == 404
    )
    assert api.delete(
        f"/administracion/productos/{prod}/imagenes/{image_id}", headers=headers()
    ).is_success
    with factory() as db:
        db.execute(text("UPDATE gestion_interna.objeto SET revisar=now()"))
        db.commit()
        while images.clean_one(db):
            pass
    assert not objects

    def failed(*args, **kwargs):
        from fastapi import HTTPException

        raise HTTPException(503, "simulado")

    monkeypatch.setattr(images, "storage", failed)
    count = scalar(factory, "select count(*) from productos")
    assert (
        api.post(
            "/administracion/productos/con-imagen",
            data={"datos": json.dumps(PRODUCT)},
            files=files,
            headers=headers(key="failure-key"),
        ).status_code
        == 503
    )
    assert scalar(factory, "select count(*) from productos") == count


def test_distinct_parallel_products_and_large_id(api, factory):
    with factory.begin() as db:
        db.execute(text("SELECT setval('productos_id_seq',10000)"))

    def create(key):
        r = api.post(
            "/administracion/productos", json=PRODUCT, headers=headers(key=key)
        )
        r.raise_for_status()
        return r.json()["producto"]

    with ThreadPoolExecutor(2) as pool:
        products = list(pool.map(create, ["parallel-first", "parallel-second"]))
    assert products[0]["id"] != products[1]["id"]
    assert all(p["sku"] == "PROD-" + str(p["id"]) for p in products)


def test_database_backstop_and_historical_conflict(api, factory):
    from sqlalchemy.exc import IntegrityError

    hire = api.post(
        "/empleados",
        headers=headers(key="old-app-guard"),
        json={**HIRE, "username": "guard.caja", "email":"guard@example.org"},
    ).json()
    with pytest.raises(IntegrityError), factory.begin() as db:
        db.execute(
            text("UPDATE usuarios SET activo=true WHERE id=:id"),
            {"id": hire["usuario_id"]},
        )
    # El caso sintético conserva una matrícula asociada a otro ID.
    with factory.begin() as db:
        db.execute(
            text("""INSERT INTO usuarios(rol_id,nombre,apellido,email,password_hash,username) VALUES (2,'Caja','Caso','historico@example.org','!','historico.caja')""")
        )
        db.execute(
            text("""INSERT INTO empleados(usuario_id,sucursal_id,puesto,numero_empleado) SELECT id,1,'Caja','EMP-10000' FROM usuarios WHERE email='historico@example.org'""")
        )
        db.execute(text("SELECT setval('empleados_id_seq',10000,false)"))
    r = api.post(
        "/empleados",
        headers=headers(key="collision-legacy"),
        json={**HIRE, "username": "conflicto.caja", "email":"conflicto@example.org"},
    )
    assert r.status_code == 409
    assert (
        scalar(factory, "select numero_empleado from empleados join usuarios on usuarios.id=empleados.usuario_id where usuarios.email='historico@example.org'")
        == "EMP-10000"
    )
    assert (
        scalar(
            factory, "select count(*) from usuarios where username='conflicto.caja'"
        )
        == 0
    )
    r = api.post(
        "/empleados",
        headers=headers(key="collision-legacy"),
        json={**HIRE, "username": "conflicto.caja", "email":"conflicto@example.org"},
    )
    assert r.json()["numero_empleado"] == "EMP-10001"


def test_orphan_after_database_failure(api, factory, monkeypatch):
    from fastapi import HTTPException

    monkeypatch.setattr(settings, "supabase_url", "https://storage.example.org")
    monkeypatch.setattr(settings, "supabase_storage_key", "test-only")
    stored = set()

    def transport(method, key, *args):
        if method == "POST":
            stored.add(key)
        else:
            stored.discard(key)

    monkeypatch.setattr(images, "storage", transport)

    def failure(db, product):
        raise HTTPException(503, "Fallo simulado después de subir")

    monkeypatch.setattr(images, "retire", failure)
    r = api.post(
        "/administracion/productos/con-imagen",
        data={"datos": json.dumps(PRODUCT)},
        files={"archivo": ("x.png", blob("PNG"), "image/png")},
        headers=headers(key="database-failure"),
    )
    assert r.status_code == 503 and len(stored) == 1
    with factory() as db:
        db.execute(
            text(
                "UPDATE gestion_interna.objeto SET revisar=now() WHERE estado='PREPARADO'"
            )
        )
        db.commit()
        while images.clean_one(db):
            pass
    assert not stored


def test_storage_http_contract(monkeypatch):
    monkeypatch.setattr(settings, "supabase_url", "https://test.example.org")
    monkeypatch.setattr(settings, "supabase_storage_key", "sb_secret_fake")
    requests = []

    def fake(method, url, **kwargs):
        requests.append((method, url, kwargs))
        return httpx.Response(200, json=[], request=httpx.Request(method, url))

    monkeypatch.setattr(images.httpx, "request", fake)
    key = "catalogo/" + "1" * 32 + ".webp"
    images.storage("POST", key, b"test", "image/webp")
    images.storage("DELETE", key)
    assert requests[0][1].endswith("/object/productos/" + key)
    assert requests[1][2]["json"] == {"prefixes": [key]}
    assert "Authorization" not in requests[0][2]["headers"]
