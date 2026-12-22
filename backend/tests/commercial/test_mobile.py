from decimal import Decimal
from datetime import timedelta
import pytest
from sqlalchemy import insert, select
from app.main import app
from app.modules.mobile.routing import get_provider
from app.modules.pos.model import access
from app.modules.branches.model import Branch
from app.modules.inventory.model import Inventory
from app.modules.products.model import Product

ADDRESS = dict(
    alias="Casa",
    destinatario="Cliente de Prueba",
    telefono="9999999999",
    calle="Calle de prueba",
    exterior="1",
    colonia="Centro",
    municipio="Calkiní",
    estado="Campeche",
    codigo_postal="24900",
    latitud="20",
    longitud="-90",
    predeterminada=True,
)
CONFIG = dict(
    habilitada=True,
    max_km="4",
    horarios=[dict(dia=i, inicio="00:00:00", fin="23:59:59.999999") for i in range(7)],
    tarifas=[dict(desde=0, hasta=2, tarifa=20), dict(desde=2, hasta=4, tarifa=30)],
    contra_entrega=True,
)
PRODUCTS = [dict(producto_id=1, cantidad=2)]


@pytest.fixture
def commerce(security_client, security_db, headers, monkeypatch):
    for bid in (1, 2):
        b = security_db.get(Branch, bid)
        b.latitud = bid
        b.longitud = -90
    security_db.commit()

    class Roads:
        def kilometres(self, origin, destination, timeout):
            return Decimal(origin[0])

    monkeypatch.setitem(app.dependency_overrides, get_provider, lambda: Roads())

    def req(method, path, uid=3, body=None, key=None):
        h = headers(uid)
        if key:
            h["Idempotency-Key"] = key
        return security_client.request(method, path, headers=h, json=body)

    return req


def expect(r, code=200):
    assert r.status_code == code, r.text
    return r.json()


def make_quote(req, modo="RECOGIDA", metodo="SPEI", **kwargs):
    return req(
        "POST",
        "/movil/cotizaciones",
        body=dict(modalidad=modo, metodo=metodo, productos=PRODUCTS, **kwargs),
    )


def test_pickup_reprice_replay_payment(commerce, security_db):
    r = commerce
    q = expect(make_quote(r, sucursal_id=1), 201)
    security_db.get(Product, 1).precio = 40
    security_db.commit()

    def buy(q, key):
        return r("POST", "/movil/checkout", body={"cotizacion_id": q}, key=key)

    assert buy(q["cotizacion_id"], "primer-intento").status_code == 409
    q = expect(make_quote(r, sucursal_id=1), 201)
    assert (
        r(
            "POST",
            "/movil/checkout",
            4,
            {"cotizacion_id": q["cotizacion_id"]},
            "otro-cliente",
        ).status_code
        == 404
    )
    oid = expect(buy(q["cotizacion_id"], "compra-recogida"), 201)["pedido_id"]
    assert expect(buy(q["cotizacion_id"], "compra-recogida"), 201)["pedido_id"] == oid
    assert buy(q["cotizacion_id"], "compra-duplicada").status_code == 409
    assert security_db.get(Inventory, 1).cantidad == 18
    pay = expect(
        r(
            "POST",
            "/pagos",
            body={
                "pedido_id": oid,
                "metodo": "SPEI",
                "monto": "80",
                "referencia": "Rastreo prueba",
            },
            key="pago-pedido",
        ),
        201,
    )
    expect(
        r(
            "PATCH",
            f"/pagos/{pay['id']}/estado",
            2,
            {"estado": "APROBADO", "motivo": "Abono verificado"},
        )
    )
    for phase in ["PREPARANDO", "LISTO_PARA_RECOGER", "ENTREGADO"]:
        expect(r("POST", f"/operacion/pedidos/{oid}/estado", 2, {"estado": phase}))
    info = expect(r("GET", f"/movil/pedidos/{oid}"))
    assert (
        info["estado"] == "ENTREGADO"
        and info["ticket_id"]
        and info["estado_pago"] == "APROBADO"
    )
    assert r("GET", f"/movil/pedidos/{oid}", 4).status_code == 404


def test_delivery_cash_and_snapshot(commerce, security_db):
    r = commerce
    aid = expect(r("POST", "/mis-domicilios", body=ADDRESS), 201)["id"]
    assert r("PUT", f"/mis-domicilios/{aid}", 4, ADDRESS).status_code == 404
    assert (
        make_quote(r, "DOMICILIO", "CONTRA_ENTREGA", domicilio_id=aid).status_code
        == 409
    )
    for bid in (1, 2):
        expect(r("PUT", f"/administracion/sucursales/{bid}/reparto", 1, CONFIG))
    security_db.get(Inventory, 1).cantidad = 0
    security_db.execute(
        access.update()
        .where(access.c.usuario_id == 5)
        .values(repartir=True, gestionar_pedidos=True)
    )
    security_db.commit()
    q = expect(make_quote(r, "DOMICILIO", "CONTRA_ENTREGA", domicilio_id=aid), 201)
    assert q["sucursal_id"] == 2 and Decimal(q["envio"]) == 20
    oid = expect(
        r(
            "POST",
            "/movil/checkout",
            body={"cotizacion_id": q["cotizacion_id"]},
            key="compra-domicilio",
        ),
        201,
    )["pedido_id"]
    expect(r("PUT", f"/mis-domicilios/{aid}", 3, {**ADDRESS, "exterior": "50"}))
    expect(
        r(
            "PUT",
            "/administracion/sucursales/2/reparto",
            1,
            {**CONFIG, "gratis_desde": "1"},
        )
    )
    assert (
        Decimal(
            expect(make_quote(r, "DOMICILIO", "CONTRA_ENTREGA", domicilio_id=aid), 201)[
                "envio"
            ]
        )
        == 0
    )
    info = expect(r("GET", f"/movil/pedidos/{oid}"))
    assert info["domicilio"]["exterior"] == "1" and Decimal(info["envio"]) == 20
    assert (
        r(
            "POST", f"/operacion/pedidos/{oid}/estado", 2, {"estado": "PREPARANDO"}
        ).status_code
        == 403
    )
    expect(r("PUT", f"/operacion/pedidos/{oid}/repartidor", 1, {"empleado_id": 2}))
    assert r("POST", "/empleados/2/suspender", 1).status_code == 409
    for phase in ["CONFIRMADO", "PREPARANDO", "LISTO_PARA_ENVIO"]:
        expect(r("POST", f"/operacion/pedidos/{oid}/estado", 1, {"estado": phase}))
    assert expect(r("GET", "/reparto/asignadas", 5))[0]["pedido_id"] == oid
    for phase in ["EN_CAMINO", "ENTREGA_FALLIDA", "EN_CAMINO"]:
        expect(
            r(
                "POST",
                f"/reparto/asignadas/{oid}/estado",
                5,
                {"estado": phase, "motivo": "Visita registrada"},
            )
        )
    assert (
        Decimal(
            str(
                expect(
                    r(
                        "POST",
                        f"/reparto/asignadas/{oid}/estado",
                        5,
                        {"estado": "ENTREGADO", "efectivo_recibido": "100"},
                    )
                )["cambio"]
            )
        )
        == 20
    )
    box = expect(
        r("POST", "/pos/cajas", 1, {"nombre": "Caja norte", "sucursal_id": 2}), 201
    )
    turn = expect(
        r("POST", "/pos/sesiones", 5, {"caja_id": box["id"], "fondo": 0}), 201
    )
    url = f"/operacion/pedidos/{oid}/conciliar/{turn['id']}"
    expect(r("POST", url, 1, {"referencia": "Recibo prueba"}))
    assert r("POST", url, 1, {"referencia": "Recibo prueba"}).status_code == 409
    assert (
        Decimal(str(expect(r("GET", "/reportes/canales", 1))["DOMICILIO"]["neto"]))
        == 80
    )


@pytest.mark.parametrize(
    "change",
    [
        {
            "tarifas": [
                dict(desde=0, hasta=3, tarifa=20),
                dict(desde=2, hasta=4, tarifa=20),
            ]
        },
        {"tarifas": [dict(desde=0, hasta=4, tarifa=-1)]},
        {"max_km": -1},
        {"horarios": []},
        {"tarifas": [dict(desde=1, hasta=4, tarifa=20)]},
    ],
)
def test_invalid_ranges(commerce, change):
    assert (
        commerce(
            "PUT", "/administracion/sucursales/1/reparto", 1, {**CONFIG, **change}
        ).status_code
        == 422
    )


def test_expire_and_release(commerce, security_db):
    from app.modules.sales.model import Sale
    from app.shared.commerce import utcnow

    r = commerce
    q = expect(make_quote(r, sucursal_id=1), 201)
    oid = expect(
        r(
            "POST",
            "/movil/checkout",
            body={"cotizacion_id": q["cotizacion_id"]},
            key="venta-vencida",
        ),
        201,
    )["pedido_id"]
    sale = security_db.scalar(select(Sale).where(Sale.pedido_id == oid))
    sale.vence_at = utcnow() - timedelta(seconds=1)
    security_db.commit()
    expect(r("POST", "/ventas/expirar", 1))
    expect(r("POST", "/ventas/expirar", 1))
    assert expect(r("GET", f"/movil/pedidos/{oid}"))["estado"] == "CANCELADO"
    assert security_db.get(Inventory, 1).cantidad == 20


@pytest.mark.parametrize(
    "km,fee", [("0", "20"), ("2", "20"), ("2.001", "30"), ("4", "30"), ("4.001", None)]
)
def test_exact_shipping_boundaries(km, fee):
    from app.modules.mobile.service import shipping
    from app.modules.mobile.schemas import Policy

    result = shipping(Policy(**CONFIG), Decimal(km), 100)
    if fee is None:
        assert result is None
    else:
        assert result[0] == Decimal(fee)


def test_real_osrm_adapter_local_http():
    from http.server import BaseHTTPRequestHandler, HTTPServer
    from threading import Thread
    from app.modules.mobile.routing import OSRM
    from app.core.config import settings
    from fastapi import HTTPException

    class Stub(BaseHTTPRequestHandler):
        def do_GET(self):
            valid = self.path.startswith("/route/v1/driving/-90,20;-91,21?")
            self.send_response(200 if valid else 502)
            self.end_headers()
            self.wfile.write(
                b'{"code":"Ok","routes":[{"distance":2400.5}]}' if valid else b"{}"
            )

        def log_message(self, *args):
            pass

    with (
        HTTPServer(("127.0.0.1", 0), Stub) as server,
        pytest.MonkeyPatch.context() as mp,
    ):
        mp.setattr(settings, "osrm_base_url", f"http://127.0.0.1:{server.server_port}")
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            assert OSRM().kilometres([20, -90], [21, -91], 1) == Decimal("2.4005")
            with pytest.raises(HTTPException) as exc:
                OSRM().kilometres([20, -90], [22, -92], 1)
            assert exc.value.status_code == 503
        finally:
            server.shutdown()
            thread.join()


def test_mobile_cancel_and_reject(commerce, security_db):
    r = commerce
    for n in range(2):
        q = expect(make_quote(r, sucursal_id=1), 201)
        oid = expect(
            r(
                "POST",
                "/movil/checkout",
                body={"cotizacion_id": q["cotizacion_id"]},
                key=f"reserva-{n}",
            ),
            201,
        )["pedido_id"]
        if n:
            pid = expect(
                r(
                    "POST",
                    "/pagos",
                    body={
                        "pedido_id": oid,
                        "metodo": "SPEI",
                        "monto": "60",
                        "referencia": "rastreo-prueba",
                    },
                    key="referencia-test",
                ),
                201,
            )["id"]
            expect(
                r(
                    "PATCH",
                    f"/pagos/{pid}/estado",
                    2,
                    {"estado": "RECHAZADO", "motivo": "Abono no recibido"},
                )
            )
        else:
            expect(r("POST", f"/mis-pedidos/{oid}/cancelar"))
        assert expect(r("GET", f"/movil/pedidos/{oid}"))["estado"] == "CANCELADO"
        assert security_db.get(Inventory, 1).cantidad == 20


def test_stock_suficiente_y_seguimiento(commerce, security_db):
    q = expect(make_quote(commerce, sucursal_id=1), 201)
    security_db.get(Inventory, 1).cantidad = 19
    security_db.commit()
    order = expect(
        commerce(
            "POST",
            "/movil/checkout",
            body={"cotizacion_id": q["cotizacion_id"]},
            key="recogida-compatible",
        ),
        201,
    )
    result = expect(commerce("GET", "/movil/pedidos?activos=true"))
    assert [p["pedido_id"] for p in result] == [order["pedido_id"]]
    assert result[0]["historial"] and security_db.get(Inventory, 1).cantidad == 17
    assert expect(commerce("GET", "/movil/pedidos", 4)) == []


def test_staff_lists_mobile_order_in_branch_scope(commerce, security_db):
    r = commerce
    q = expect(make_quote(r, sucursal_id=1), 201)
    oid = expect(
        r("POST", "/movil/checkout", body={"cotizacion_id": q["cotizacion_id"]}, key="lista-personal"),
        201,
    )["pedido_id"]
    mine = expect(r("GET", f"/movil/pedidos/{oid}"))

    listed = expect(r("GET", "/pedidos", 2, None))
    row = next(p for p in listed["pedidos"] if p["id"] == oid)
    assert row["sucursal_id"] == 1 and row["estado"] == "PENDIENTE"
    assert row["numero_pedido"] == mine["folio"]
    assert Decimal(row["total"]) == Decimal(mine["total"])

    staff = expect(r("GET", f"/movil/pedidos/{oid}", 2))
    assert staff["pedido_id"] == oid and staff["total"] == mine["total"]

    other = expect(r("GET", "/pedidos", 5, None))
    assert all(p["id"] != oid for p in other["pedidos"])
    assert r("GET", f"/movil/pedidos/{oid}", 5).status_code == 403
    assert r("GET", "/pedidos", 3).status_code == 403


def test_osrm_delivery_auto_or_selected(commerce, security_db, monkeypatch):
    import httpx
    from app.core.config import settings
    from app.modules.mobile.routing import OSRM

    for bid in (1, 2):
        expect(commerce("PUT", f"/administracion/sucursales/{bid}/reparto", 1, CONFIG))
    aid = expect(commerce("POST", "/mis-domicilios", body=ADDRESS), 201)["id"]
    monkeypatch.setattr(settings, "osrm_base_url", "https://routing.example.test")
    calls = []

    def route(request):
        calls.append(request.url.path)
        assert request.url.host == "routing.example.test"
        lat = Decimal(request.url.path.split(",")[1].split(";")[0])
        return httpx.Response(200, json={"code": "Ok", "routes": [{"distance": 3200 if lat == 1 else 1200}]})

    with httpx.Client(transport=httpx.MockTransport(route)) as client:
        monkeypatch.setitem(app.dependency_overrides, get_provider, lambda: OSRM(client))
        automatic = expect(make_quote(commerce, "DOMICILIO", domicilio_id=aid), 201)
        assert automatic["sucursal_id"] == 2
        assert Decimal(automatic["distancia_km"]) == Decimal("1.2")
        assert Decimal(automatic["envio"]) == 20
        selected = expect(make_quote(commerce, "DOMICILIO", domicilio_id=aid, sucursal_id=1), 201)
        assert selected["sucursal_id"] == 1
        assert Decimal(selected["distancia_km"]) == Decimal("3.2")
        assert Decimal(selected["envio"]) == 30 and Decimal(selected["total"]) == 90
        assert len(calls) == 3
        security_db.get(Inventory, 1).cantidad = 0
        security_db.commit()
        assert make_quote(commerce, "DOMICILIO", domicilio_id=aid, sucursal_id=1).status_code == 409
        assert len(calls) == 3


def test_mobile_invoice_visibility_and_duplicate_control(commerce, security_db):
    from app.modules.invoices.model import Invoice
    from app.modules.payments.model import Payment
    from app.modules.sales.model import Sale
    from .test_workflows import invoice_data

    r = commerce
    quote_id = expect(make_quote(r, sucursal_id=1), 201)["cotizacion_id"]
    oid = expect(r("POST", "/movil/checkout", body={"cotizacion_id": quote_id},
                   key="invoice-checkout"), 201)["pedido_id"]
    path = f"/movil/pedidos/{oid}"
    assert expect(r("GET", path))["facturacion"] is None
    sale = security_db.scalar(select(Sale).where(Sale.pedido_id == oid))
    data = invoice_data(sale.id)
    assert r("POST", "/facturas", body=data, key="invoice-unpaid").status_code == 409
    pay = expect(r("POST", "/pagos", body=dict(pedido_id=oid, metodo="SPEI", monto="60",
                 referencia="Pago de prueba"), key="invoice-payment"), 201)
    expect(r("PATCH", f"/pagos/{pay['id']}/estado", 2, dict(estado="APROBADO", motivo="Verificado")))
    assert r("GET", path, 4).status_code == 404
    assert expect(r("GET", path, 1))["facturacion"] is None
    assert expect(r("GET", path))["facturacion"] == dict(venta_id=sale.id, cliente_id=10, estado=None)
    assert r("POST", "/facturas", 4, data, "invoice-foreign").status_code == 403
    assert r("POST", "/facturas", 3, dict(data, cliente_id=11), "invoice-forged").status_code == 403
    request = expect(r("POST", "/facturas", 3, data, "invoice-first"), 201)
    assert request["uuid"] is None and request["estado"] == "PENDIENTE"
    assert expect(r("POST", "/facturas", 3, data, "invoice-first"), 201)["id"] == request["id"]
    assert r("POST", "/facturas", 3, data, "invoice-second").status_code == 409
    assert len(security_db.scalars(select(Invoice)).all()) == 1
    summary = expect(r("GET", path))["facturacion"]
    assert set(summary) == {"estado", "venta_id", "cliente_id"} and summary["estado"] == "PENDIENTE"
    detail = f"/facturas/{request['id']}"
    assert r("GET", detail, 4).status_code == 403
    assert expect(r("GET", "/facturas", 4)) == []
    assert expect(r("GET", "/facturas?estado=PENDIENTE", 1))[0]["email_fiscal"] == data["email_fiscal"]
    assert r("POST", detail + "/notificar", 3).status_code == 403
    assert r("POST", detail + "/notificar", 1).status_code == 409
    expect(r("PATCH", detail + "/estado", 1, dict(estado="CANCELADA", motivo="A petición del cliente")))
    assert expect(r("GET", path))["facturacion"]["estado"] == "CANCELADA"
    assert security_db.get(Payment, pay["id"]).estado == "APROBADO"
    assert security_db.get(Inventory, 1).cantidad == 18
