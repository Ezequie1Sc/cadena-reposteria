from sqlalchemy import select

from app.modules.branches.model import Branch
from app.modules.employees.model import Employee
from app.modules.sales.model import Sale
from tests.commercial.test_workflows import confirm, invoice_data, payment, post, sale


def test_branch_directory_filters_by_employee_assignment(security_client, security_db, headers):
    for branch in security_db.scalars(select(Branch)):
        branch.latitud = 20
        branch.longitud = -90
    security_db.commit()

    for uid, expected in ((1, {1, 2}), (2, {1}), (3, {1, 2}), (5, {2})):
        branches = security_client.get("/sucursales", headers=headers(uid))
        nearby = security_client.get(
            "/sucursales-cercanas?latitud=20&longitud=-90", headers=headers(uid)
        )
        assert branches.status_code == nearby.status_code == 200
        assert {item["id"] for item in branches.json()["sucursales"]} == expected
        assert {item["id"] for item in nearby.json()} == expected

    assert security_client.get("/sucursales/2", headers=headers(2)).status_code == 403
    filtered = security_client.get("/sucursales?busqueda=S2", headers=headers(2))
    assert filtered.json()["sucursales"] == []


def test_employee_transfer_keeps_sale_history_and_scopes_replays(security_client, security_db, headers):
    client = security_client
    original = sale(client, headers)
    sale_id = original["id"]
    payment_id = payment(client, headers, sale_id)["id"]
    assert confirm(client, headers, payment_id).status_code == 200
    invoice = post(client, headers, "/facturas", invoice_data(sale_id))
    assert invoice.status_code == 201
    ticket = client.post(f"/tickets/venta/{sale_id}", headers=headers(2))
    assert ticket.status_code == 200
    employee = security_db.scalar(select(Employee).where(Employee.usuario_id == 2))
    employee.sucursal_id = 2
    security_db.commit()

    for path in (
        f"/ventas/{sale_id}", f"/ventas/{sale_id}/historial",
        f"/pagos/{payment_id}", f"/tickets/{ticket.json()['id']}/imprimir",
        f"/facturas/{invoice.json()['id']}", "/inventarios/1", "/pedidos/21",
    ):
        assert client.get(path, headers=headers(2)).status_code == 403, path
    replay = post(
        client, headers, "/pagos",
        {"venta_id": sale_id, "metodo": "EFECTIVO", "monto": "60.00"},
        key="payment-test-01",
    )
    assert replay.status_code == 403
    assert client.get("/inventarios/2", headers=headers(2)).status_code == 200
    stored = security_db.get(Sale, sale_id)
    assert (stored.sucursal_id, stored.empleado_id) == (1, employee.id)
    assert client.get(f"/ventas/{sale_id}", headers=headers(1)).status_code == 200
