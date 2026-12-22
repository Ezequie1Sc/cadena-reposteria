from decimal import Decimal
import pytest
from sqlalchemy import func, select
from app.modules.inventory.model import Inventory
from app.modules.sales.model import Sale
from app.modules.pos.model import ledger
from app.modules.products.model import Product


@pytest.fixture
def counter(security_client, headers):
    c = security_client
    r = c.post(
        "/pos/cajas", headers=headers(1), json={"nombre": "Mostrador", "sucursal_id": 1}
    )
    assert r.status_code == 201, r.text
    r = c.post(
        "/pos/sesiones",
        headers=headers(2),
        json={"caja_id": r.json()["id"], "fondo": "100.00"},
    )
    assert r.status_code == 201, r.text
    return r.json()["id"]


def charge(c, h, sid, key="venta-caja-01", **kwargs):
    payload = {
        "sesion_id": sid,
        "compra": {"productos": [{"producto_id": 1, "cantidad": 1}]},
        "metodo": "EFECTIVO",
        "efectivo_recibido": "500",
    }
    return c.post(
        "/pos/checkout",
        headers={**h(2), "Idempotency-Key": key},
        json={**payload, **kwargs},
    )


def test_cash_return_and_close(security_client, headers, counter, security_db):
    c = security_client
    security_db.get(Product, 1).precio = Decimal("338")
    security_db.commit()
    ticket = charge(c, headers, counter)
    assert ticket.status_code == 201, ticket.text
    t = ticket.json()
    assert t["cambio"] == "162.00" and t["pagos"][0]["monto"] == "338.00"
    assert t["venta"]["estado"] == "CONFIRMADA" and t["pagado"]
    assert charge(c, headers, counter).json()["id"] == t["id"]
    assert charge(c, headers, counter, efectivo_recibido="600").status_code == 409
    assert (
        charge(
            c, headers, counter, key="efectivo-corto", efectivo_recibido="337"
        ).status_code
        == 409
    )
    assert security_db.scalar(select(func.count()).select_from(Sale)) == 1
    p = f"/pos/sesiones/{counter}"
    assert (
        Decimal(str(c.get(p + "/arqueo", headers=headers(2)).json()["esperado"])) == 438
    )
    assert c.get(f"/tickets/{t['id']}/descargar", headers=headers(2)).status_code == 200
    r = {
        "sesion_id": counter,
        "motivo": "Producto dañado",
        "productos": [{"producto_id": 1, "cantidad": 1}],
    }
    url = f"/pos/ventas/{t['venta']['id']}/devoluciones"
    assert (
        c.post(
            url, headers={**headers(2), "Idempotency-Key": "dev-empleado"}, json=r
        ).status_code
        == 403
    )
    for key, status in [
        ("devolver-001", 201),
        ("devolver-001", 201),
        ("devolver-002", 409),
    ]:
        res = c.post(url, headers={**headers(1), "Idempotency-Key": key}, json=r)
        assert res.status_code == status, res.text
    assert security_db.get(Inventory, 1).cantidad == 19
    assert (
        Decimal(
            str(
                c.post(p + "/cerrar", headers=headers(2), json={"contado": 99}).json()[
                    "diferencia"
                ]
            )
        )
        == -1
    )
    assert charge(c, headers, counter, key="caja-cerrada").status_code == 409


@pytest.mark.parametrize("method", ["TARJETA", "SPEI"])
def test_verified_external(security_client, headers, counter, method):
    c = security_client
    data = dict(metodo=method, efectivo_recibido=None, referencia="BANCO-123")
    assert charge(c, headers, counter, **data).status_code == 422
    r = charge(c, headers, counter, verificado=True, **data)
    assert r.status_code == 201, r.text
    assert (
        charge(
            c, headers, counter, key="otro-intento", verificado=True, **data
        ).status_code
        == 409
    )
    assert (
        Decimal(
            str(
                c.get(f"/pos/sesiones/{counter}/arqueo", headers=headers(2)).json()[
                    "esperado"
                ]
            )
        )
        == 100
    )


def test_held_and_catalog(security_client, security_db, headers, counter):
    c = security_client
    assert (
        c.get("/pos/catalogo?q=TEST-1", headers=headers(2)).json()[0]["cantidad"] == 20
    )
    assert c.get("/pos/catalogo?sucursal_id=2", headers=headers(2)).status_code == 403
    path = f"/pos/sesiones/{counter}/carritos"
    body = {"productos": [{"producto_id": 1, "cantidad": 2}]}
    item = c.post(path, headers=headers(2), json=body)
    assert item.status_code == 201, item.text
    assert security_db.get(Inventory, 1).cantidad == 20
    assert c.get(path, headers=headers(5)).status_code == 404
    security_db.get(Inventory, 1).cantidad = 0
    security_db.commit()
    assert (
        charge(
            c, headers, counter, compra=None, carrito_id=item.json()["id"]
        ).status_code
        == 409
    )
    assert c.delete(path + "/" + str(item.json()["id"]), headers=headers(2)).is_success
    assert c.delete("/pos/sucursales/1/productos/1", headers=headers(1)).is_success
    assert c.get("/pos/catalogo", headers=headers(2)).json() == []
    assert c.put("/pos/sucursales/1/productos/1", headers=headers(1)).is_success
    assert (
        c.get("/pos/catalogo?agotados=true", headers=headers(2)).json()[0]["cantidad"]
        == 0
    )
    assert c.get("/pos/categorias", headers=headers(2)).is_success


def test_legacy_http_disabled_and_late_failure(
    security_client, security_db, headers, counter, monkeypatch
):
    from app.modules.pos import service
    from app.modules.payments.model import Payment
    from app.modules.tickets.model import Ticket
    from app.modules.inventory.model import InventoryMovement
    from app.shared.commerce_models import IdempotencyRecord

    c = security_client
    old = c.post(
        "/ventas",
        headers={**headers(2), "Idempotency-Key": "venta-antigua"},
        json={"sucursal_id": 1, "productos": [{"producto_id": 1, "cantidad": 1}]},
    )
    assert old.status_code == 410

    def fail(*args):
        raise RuntimeError("detalle-privado")

    monkeypatch.setattr(service, "finish_idempotency", fail)
    r = charge(c, headers, counter)
    assert r.status_code == 500 and "detalle-privado" not in r.text
    for model in [Sale, Payment, Ticket, ledger, InventoryMovement, IdempotencyRecord]:
        assert security_db.scalar(select(func.count()).select_from(model)) == 0
    assert security_db.get(Inventory, 1).cantidad == 20


def test_cash_movements_and_consecutive_sales(security_client, headers, counter):
    c = security_client
    p = f"/pos/sesiones/{counter}"
    for key in ("venta-consecutiva-1", "venta-consecutiva-2"):
        assert charge(c, headers, counter, key=key).status_code == 201
    for uid, kind, value, key, status in [
        (2, "INGRESO", 50, "entrada-1", 200),
        (2, "RETIRO", 20, "retiro-01", 403),
        (1, "RETIRO", 211, "retiro-02", 409),
        (1, "RETIRO", 10, "retiro-03", 200),
    ]:
        r = c.post(
            p + "/movimientos",
            headers={**headers(uid), "Idempotency-Key": key},
            json={"tipo": kind, "importe": value, "motivo": "Prueba de caja"},
        )
        assert r.status_code == status, r.text
    assert Decimal(c.get(p + "/arqueo", headers=headers(2)).json()["esperado"]) == 200
    assert c.get(p + "/resumen", headers=headers(2)).json()["cobros"] == 2


def test_caja_privada_y_reintento(security_db, security_client, headers, counter):
    from app.modules.employees.model import Employee
    from app.modules.pos.model import access

    security_db.scalar(select(Employee).where(Employee.usuario_id == 5)).sucursal_id = 1
    security_db.commit()
    url = f"/pos/sesiones/{counter}"
    for action in ("resumen", "movimientos", "arqueo"):
        assert (
            security_client.get(url + "/" + action, headers=headers(5)).status_code
            == 404
        )
    assert security_client.get("/pos/sesiones", headers=headers(5)).json() == []
    body = {"tipo": "INGRESO", "importe": 10, "motivo": "Ajuste autorizado"}
    h = {**headers(2), "Idempotency-Key": "movimiento-caja"}
    assert security_client.post(url + "/movimientos", headers=h, json=body).is_success
    security_db.execute(
        access.update().where(access.c.usuario_id == 2).values(operar_caja=False)
    )
    security_db.commit()
    assert (
        security_client.post(url + "/movimientos", headers=h, json=body).status_code
        == 403
    )
    security_db.execute(access.delete().where(access.c.usuario_id == 2))
    security_db.commit()
    assert security_client.get("/auth/me", headers=headers(2)).json()["permisos"] == []
    assert security_client.get("/pos/catalogo", headers=headers(2)).status_code == 403


def test_multiples_pagos_no_multiplican_venta(
    security_db, security_client, headers, counter
):
    from app.modules.payments.model import Payment

    ticket = charge(security_client, headers, counter).json()
    security_db.add(
        Payment(
            venta_id=ticket["venta"]["id"],
            metodo_pago_id=1,
            monto=30,
            estado="REEMBOLSADO",
        )
    )
    security_db.commit()
    row = security_client.get("/reportes/canales", headers=headers(1)).json()["FISICA"]
    assert Decimal(row["productos"]) == Decimal(row["neto"]) == 30


def test_customer_lookup_and_counter_sale(security_client, security_db, headers, counter):
    from app.modules.customers.model import Customer

    c = security_client
    path = f"/pos/sesiones/{counter}/clientes"
    person = security_db.get(Customer, 10)
    person.telefono = "9991234567"
    security_db.commit()
    for term in ("999123", "user3@", "Cliente Prueba"):
        response = c.get(path, params={"q": term}, headers=headers(2))
        assert response.status_code == 200, response.text
        assert response.json()[0] == {"id": 10, "nombre": "Cliente Prueba"}
    assert c.get(path+"?q=Prueba", headers=headers(5)).status_code == 404
    assert c.get(path+"?q=Prueba", headers=headers(3)).status_code == 403
    basket = {"cliente_id": 10, "productos": [{"producto_id": 1, "cantidad": 1}]}
    assert charge(c, headers, counter, compra=basket).status_code == 201
    assert security_db.scalar(select(Sale.cliente_id)) == 10
    person.activo = False
    security_db.commit()
    assert c.get(path+"?q=user3", headers=headers(2)).json() == []
    assert charge(c, headers, counter, key="otro-cliente", compra=basket).status_code == 409


def test_edited_cart_is_single_use(security_client, security_db, headers, counter):
    from app.modules.tickets.model import Ticket
    from app.modules.inventory.model import InventoryMovement

    c = security_client
    path = f"/pos/sesiones/{counter}/carritos"
    basket = {"cliente_id": 10, "productos": [{"producto_id": 1, "cantidad": 1}]}
    h = {**headers(2), "Idempotency-Key": "pausar-unico"}
    saved = c.post(path, headers=h, json=basket)
    assert saved.status_code == 201, saved.text
    cid = saved.json()["id"]
    assert c.post(path, headers=h, json=basket).json()["id"] == cid
    assert c.post(path, headers=h, json=dict(basket, cliente_id=None)).status_code == 409
    detail = c.get(f"{path}/{cid}", headers=headers(2)).json()
    assert detail["cliente"]["id"] == 10 and detail["catalogo"][0]["cantidad"] == 20
    update = f"{path}/{cid}/pausar"
    h["Idempotency-Key"] = "actualizar-unico"
    basket["productos"][0]["cantidad"] = 2
    newer = c.post(update, headers=h, json=basket).json()["id"]
    assert c.post(update, headers=h, json=basket).json()["id"] == newer
    assert len(c.get(path, headers=headers(2)).json()) == 1
    assert charge(c, headers, counter, compra=None, carrito_id=cid).status_code == 409
    assert security_db.get(Inventory, 1).cantidad == 20
    basket["productos"][0]["cantidad"] = 3
    edit = dict(compra=None, carrito_id=newer, edicion=basket, total_esperado="90.00")
    assert charge(c, headers, counter, **dict(edit, total_esperado="80")).status_code == 409
    assert security_db.get(Inventory, 1).cantidad == 20
    paid = charge(c, headers, counter, **edit)
    assert paid.status_code == 201, paid.text
    assert charge(c, headers, counter, **edit).json()["id"] == paid.json()["id"]
    assert charge(c, headers, counter, key="otro-intento", **edit).status_code == 409
    assert c.get(path, headers=headers(2)).json() == []
    assert security_db.get(Inventory, 1).cantidad == 17
    assert security_db.scalar(select(Sale.cliente_id)) == 10
    for table in (Sale, Ticket, InventoryMovement, ledger):
        assert security_db.scalar(select(func.count()).select_from(table)) == 1


def test_reportes_netos_por_sucursal(security_client, headers, counter, security_db):
    from app.modules.payments.model import Payment

    c = security_client
    security_db.get(Product, 1).precio = Decimal("30.13")
    security_db.commit()
    ticket = charge(c, headers, counter, compra={
        "productos": [{"producto_id": 1, "cantidad": 3}]
    }).json()
    vid = ticket["venta"]["id"]
    stock = security_db.get(Inventory, 1).cantidad

    def report(path):
        response = c.get("/reportes/" + path, headers=headers(1))
        assert response.status_code == 200, response.text
        return response.json()

    for i in range(1, 4):
        response = c.post(
            f"/pos/ventas/{vid}/devoluciones",
            headers={**headers(1), "Idempotency-Key": f"retorno-parcial-{i}"},
            json={"sesion_id": counter, "motivo": "Devolución parcial",
                  "productos": [{"producto_id": 1, "cantidad": 1}]},
        )
        assert response.status_code == 201, response.text
        net = Decimal("30.13") * (3 - i)
        assert Decimal(report("dashboard?zona_horaria=UTC")["ingresos_mes"]) == net
        assert Decimal(report("canales")["FISICA"]["neto"]) == net
        assert Decimal(report("pagos?solo_confirmados=true")[0]["total"]) == net
        rows = report("ventas?zona_horaria=UTC&agrupacion=sucursal&orden=total_asc")
        assert rows[0]["ventas"] == 0 or net == 0
        assert Decimal(rows[0]["total_periodo"]) == net
        products = report("productos?sucursal_id=1")
        if net:
            assert products[0]["cantidad"] == 3 - i
            assert Decimal(products[0]["total"]) == net
        else:
            assert products == []
        assert security_db.get(Inventory, 1).cantidad == stock

    payment = security_db.scalar(select(Payment).where(Payment.venta_id == vid))
    for state in ["EN_PROCESO", "REEMBOLSADO"]:
        payment.estado = state
        security_db.commit()
        assert report("ventas?zona_horaria=UTC") == []
        assert report("pagos?solo_confirmados=true") == []
        assert report("productos") == []
        assert Decimal(report("dashboard?zona_horaria=UTC")["ingresos_mes"]) == 0
    assert Decimal(report("canales")["FISICA"]["neto"]) == 0


def test_reportes_excluyen_cancelaciones_y_pagos_incompatibles(
    security_client, headers, counter, security_db
):
    from app.modules.payments.model import Payment

    c = security_client
    vid = charge(c, headers, counter).json()["venta"]["id"]
    sale = security_db.get(Sale, vid)
    payment = security_db.scalar(select(Payment).where(Payment.venta_id == vid))
    for state, currency, amount in [
        ("CANCELADA", "MXN", 30),
        ("CONFIRMADA", "USD", 30),
        ("CONFIRMADA", "MXN", 29),
    ]:
        sale.estado, payment.moneda, payment.monto = state, currency, amount
        security_db.commit()
        for path in ("ventas?zona_horaria=UTC", "productos", "pagos?solo_confirmados=true"):
            assert c.get("/reportes/" + path, headers=headers(1)).json() == []
        assert c.get("/reportes/canales", headers=headers(1)).json() == {}


def test_ranking_productos_por_inventario_y_unidades(security_client, headers, counter, security_db):
    c = security_client
    for i in (2, 3):
        security_db.add(Product(id=i, categoria_id=1, nombre=f"Pan {i}", sku=f"REP-{i}",
                                precio=Decimal("2.01"), activo=True))
    security_db.flush()
    for bid in (1, 2):
        security_db.add(Inventory(producto_id=bid + 1, sucursal_id=bid, cantidad=5, stock_minimo=0))
    security_db.commit()
    result = charge(c, headers, counter, compra={"productos": [
        {"producto_id": 1, "cantidad": 1}, {"producto_id": 2, "cantidad": 2},
    ]})
    assert result.status_code == 201, result.text
    url = "/reportes/productos?sucursal_id=1"
    top = c.get(url + "&limit=1", headers=headers(1)).json()[0]
    assert top["producto_id"] == 2 and Decimal(top["total_periodo"]) == Decimal("34.02")
    low = c.get(url + "&menos_vendidos=true", headers=headers(1)).json()
    assert [row["producto_id"] for row in low] == [1, 2]
    other = c.get("/reportes/productos?sucursal_id=2&menos_vendidos=true", headers=headers(1))
    assert [row["producto_id"] for row in other.json()] == [1, 3]
    assert all(row["cantidad"] == 0 for row in other.json())
