import pytest
from sqlalchemy import event
from app.modules.staff.service import list_accounts
from app.core.roles import RoleID
from app.modules.users.model import User
from app.modules.employees.model import Employee
from app.modules.products.model import Product
from app.modules.inventory.model import Inventory
from tests.commercial.test_pos_v3 import counter


@pytest.mark.parametrize("size", [1, 10, 50, 100])
def test_staff_budget(security_db, size):
    for i in range(size):
        user = User(
            rol_id=2,
            username=f"bench{i}",
            nombre="Test",
            apellido="Local",
            activo=False,
        )
        security_db.add(user)
        security_db.flush()
        security_db.add(
            Employee(
                usuario_id=user.id,
                sucursal_id=1,
                numero_empleado=f"BEN{i}",
                puesto="Caja",
            )
        )
    security_db.commit()
    calls = []

    def count(*args):
        calls.append(args[2])

    event.listen(security_db.bind, "before_cursor_execute", count)
    try:
        result = list_accounts(security_db, RoleID.EMPLEADO, None, None, None, 0, size)
        assert len(result["items"]) == size and len(calls) <= 3
    finally:
        event.remove(security_db.bind, "before_cursor_execute", count)


@pytest.mark.parametrize("size", [1, 10, 50, 100])
@pytest.mark.parametrize("mode", ["pos", "pedido"])
def test_volumen(security_client, security_db, headers, counter, size, mode):
    products = [
        Product(categoria_id=1, nombre="Pastel", sku=f"V-{i}", precio=3)
        for i in range(size)
    ]
    security_db.add_all(products)
    security_db.flush()
    security_db.add_all(
        [
            Inventory(producto_id=p.id, sucursal_id=1, cantidad=2, stock_minimo=0)
            for p in products
        ]
    )
    lines = [{"producto_id": p.id, "cantidad": 2} for p in products]
    security_db.commit()
    path, body = (
        (
            "/pos/checkout",
            dict(
                sesion_id=counter,
                compra=dict(productos=lines),
                metodo="EFECTIVO",
                efectivo_recibido=1000,
            ),
        )
        if mode == "pos"
        else ("/pedidos", dict(sucursal_id=1, cliente_id=10, productos=lines))
    )
    response = security_client.post(
        path, json=body, headers={**headers(2), "Idempotency-Key": "volumen-local"}
    )
    assert response.status_code == 201, response.text


@pytest.mark.parametrize("size", [1, 10, 50])
def test_seguimiento_dos_lecturas(security_db, size):
    from app.modules.orders.model import Order
    from app.modules.mobile.model import quote, dispatch
    from app.modules.mobile.operations import tracking_page
    from app.shared.commerce import utcnow
    from sqlalchemy import select

    for i in range(size):
        order = Order(
            numero_pedido=f"MO-{i}",
            cliente_id=10,
            sucursal_id=1,
            estado="PENDIENTE",
            subtotal=3,
            total=3,
        )
        security_db.add(order)
        security_db.flush()
        qid = security_db.scalar(
            quote.insert()
            .values(cliente_id=10, solicitud={}, oferta={}, vence=utcnow())
            .returning(quote.c.id)
        )
        security_db.execute(
            dispatch.insert().values(
                pedido_id=order.id, cotizacion_id=qid, fase="RECIBIDO"
            )
        )
    security_db.commit()
    calls = []

    def count(*args):
        calls.append(args[2])

    event.listen(security_db.bind, "before_cursor_execute", count)
    try:
        scoped = select(dispatch.c.pedido_id).join(Order).where(Order.cliente_id == 10)
        assert len(tracking_page(security_db, scoped, size, 0, descending=True)) == size
        assert len(calls) == 2
    finally:
        event.remove(security_db.bind, "before_cursor_execute", count)


@pytest.mark.parametrize(
    "path,key", [("/productos", "productos"), ("/inventarios", "inventarios")]
)
def test_paginacion_con_total_estable(security_client, headers, path, key):
    first = security_client.get(path + "?limit=1", headers=headers(1))
    assert first.status_code == 200 and len(first.json()[key]) == 1
    empty = security_client.get(path + "?limit=1&offset=500", headers=headers(1)).json()
    assert empty[key] == [] and empty["total"] == first.json()["total"]
