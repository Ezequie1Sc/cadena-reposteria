"""Race checks on actual PostgreSQL, using different sessions and workers."""

from concurrent.futures import ThreadPoolExecutor
from threading import Barrier
from datetime import datetime, timedelta, timezone
from decimal import Decimal
import pytest
from fastapi import HTTPException
from sqlalchemy import select, func, text
from app.modules.users.model import User
from app.modules.employees.model import Employee
from app.modules.payments.model import PaymentMethod, Payment
from app.modules.sales.model import Sale
from app.modules.inventory.model import Inventory, InventoryMovement
from app.modules.sales.schemas import SaleCreate
from app.modules.sales.service import create_sale, cancel_sale
from app.modules.payments.schemas import PaymentCreate, PaymentTransition
from app.modules.payments.service import create_payment, transition_payment
from app.shared.commerce import CancelRequest, DateFilters
from app.modules.reports.repository import sales_totals


@pytest.fixture
def commerce_pg(pg_case):
    factory, ids = pg_case
    with factory() as db:
        db.execute(text("INSERT INTO roles(id) VALUES(1),(2)"))
        actors = []
        for i in range(2):
            user = User(
                rol_id=2,
                nombre="Test",
                apellido="Test",
                email=f"race{i}@example.com",
                password_hash="not-a-login-hash",
                activo=True,
            )
            db.add(user)
            db.flush()
            actors.append(user.id)
            from app.modules.pos.model import access

            db.execute(
                access.insert().values(
                    usuario_id=user.id,
                    vender=True,
                    operar_caja=True,
                    gestionar_pedidos=True,
                )
            )
            db.add(
                Employee(
                    usuario_id=user.id,
                    sucursal_id=ids["branch"],
                    numero_empleado=f"R{i}",
                    puesto="Caja",
                    activo=True,
                )
            )
        admin = User(
            rol_id=1,
            nombre="Admin",
            apellido="Test",
            email="adminrace@example.com",
            password_hash="not-a-login-hash",
            activo=True,
        )
        db.add(admin)
        db.flush()
        ids["admin"] = admin.id
        from app.modules.pos.service import add
        from app.modules.pos.model import register, shift

        db.flush()
        ids["shifts"] = []
        for uid in actors:
            box = add(db, register, nombre=f"Caja {uid}", sucursal_id=ids["branch"])
            emp = db.scalar(select(Employee).where(Employee.usuario_id == uid))
            row = add(db, shift, caja_id=box["id"], empleado_id=emp.id, fondo=100)
            ids["shifts"].append(row["id"])
        db.add(PaymentMethod(codigo="EFECTIVO", nombre="Efectivo", activo=True))
        db.commit()
    return factory, ids, actors


def data(ids, qty=2):
    return SaleCreate(
        sucursal_id=ids["branch"],
        productos=[{"producto_id": ids["product"], "cantidad": qty}],
    )


def simultaneous(fn):
    barrier = Barrier(2)

    def run(i):
        barrier.wait(timeout=10)
        try:
            return fn(i)
        except HTTPException as exc:
            return exc.status_code

    with ThreadPoolExecutor(max_workers=2) as pool:
        return list(pool.map(run, range(2)))


@pytest.mark.parametrize("scenario", ["created", "active", "expired", "sold_out", "delivery", "race",
                                      "cancel_confirmed", "legacy", "pending", "ambiguous",
                                      "manual", "legacy_lookup", "mixed_products", "native_distinct", "native_late", "native_resolution", "native_reconcile"])
def test_checkout_pro_concurrent_attempts_and_webhooks(commerce_pg, monkeypatch, scenario):
    from app.core.config import settings
    from app.modules.customers.model import Customer
    from app.modules.mobile import service
    from app.modules.mobile.model import mp_event
    from app.modules.mobile.schemas import Confirm, QuoteRequest
    from app.modules.payments.checkout import reserve, apply_payment
    from app.modules.tickets.model import Ticket

    from pydantic import SecretStr
    factory, ids, _ = commerce_pg
    monkeypatch.setattr(settings, "mercado_pago_enabled", True)
    monkeypatch.setattr(settings, "mercado_pago_access_token", "synthetic-pro-access")
    monkeypatch.setattr(settings, "mercado_pago_webhook_secret", "synthetic-pro-secret")
    monkeypatch.setattr(settings, "mercado_pago_collector_id", 42)
    monkeypatch.setattr(settings, "mercado_pago_application_id", 99)
    monkeypatch.setattr(settings, "mercado_pago_notification_url", "https://api.example.test/webhooks/mercado-pago")
    monkeypatch.setattr(settings, "mercado_pago_success_url", "https://app.example.test/ok")
    monkeypatch.setattr(settings, "mercado_pago_failure_url", "https://app.example.test/fail")
    monkeypatch.setattr(settings, "mercado_pago_pending_url", "https://app.example.test/pending")
    monkeypatch.setattr(settings, "mercado_pago_environment", "test")
    monkeypatch.setattr(settings, "mercado_pago_homologacion", True)
    monkeypatch.setattr(settings, "mercado_pago_native_payments_enabled", True)
    monkeypatch.setattr(settings, "mp_native_public_key", "TEST-native-pk")
    monkeypatch.setattr(settings, "mp_native_access_token", SecretStr("TEST-native-access"))
    monkeypatch.setattr(settings, "mp_native_collector_id", 42)
    monkeypatch.setattr(settings, "mp_native_application_id", 199)
    monkeypatch.setattr(settings, "mp_native_webhook_secret", SecretStr("synthetic-native-secret"))
    with factory() as db:
        db.execute(text("INSERT INTO roles(id) VALUES(3)"))
        actor = User(rol_id=3, nombre="Cliente", apellido="Test", email="mp@example.org",
                     password_hash="not-a-login-hash", activo=True)
        db.add(actor)
        db.flush()
        uid = actor.id
        db.get(Customer, ids["customer"]).usuario_id = uid
        db.add(PaymentMethod(codigo="MERCADO_PAGO", nombre="Mercado Pago"))
        db.commit()
        quote = service.estimate(db, actor, QuoteRequest(modalidad="RECOGIDA", metodo="MERCADO_PAGO",
            sucursal_id=ids["branch"], productos=[dict(producto_id=ids["product"], cantidad=2)]), None)
        oid = service.checkout(db, actor, Confirm(cotizacion_id=quote["cotizacion_id"]), "order-key")["pedido_id"]

    if scenario == "created":
        from app.modules.mobile.model import mp_attempt
        from app.modules.payments import checkout, mercado_pago, mp_orders

        now = [datetime(2030, 1, 1, tzinfo=timezone.utc)]
        monkeypatch.setattr(mp_orders, "utcnow", lambda: now[0])
        monkeypatch.setattr("app.shared.commerce.utcnow", lambda: now[0])
        with factory() as db:
            db.scalar(select(Sale)).vence_at = now[0] + timedelta(hours=1)
            db.commit()
        calls = []
        url = "https://www.mercadopago.com.mx/checkout/v1/redirect?pref_id=ORDTST765"

        def create(method, path, **kwargs):
            calls.append((method, path))
            body = kwargs["json"]
            assert kwargs["idempotency_key"] and body["processing_mode"] == "manual"
            return dict(id="ORDTST765", type="online", processing_mode="manual", status="created",
                        external_reference=body["external_reference"], total_amount="20.00",
                        currency="MXN", country_code="MEX", integration_data={"application_id": "99"},
                        user_id="42", last_updated_date=now[0].isoformat(), checkout_url=url,
                        created_date=now[0].isoformat(), expiration_time="PT1794S")

        monkeypatch.setattr(mercado_pago, "request", create)
        for _ in range(2):
            with factory() as db:
                result = checkout.start(db, db.get(User, uid), oid, "checkout-created")
                assert result["accion"] == "ABRIR_CHECKOUT" and result["checkout_url"] == url
        with factory() as db:
            attempt = db.execute(select(mp_attempt)).mappings().one()
            assert attempt["orden_externa"] == "ORDTST765" and attempt["checkout_url"] == url
            now[0] += timedelta(seconds=1794)
            assert checkout.overview(db, attempt["pago_id"])["checkout_url"] is None
            assert db.scalars(select(Payment)).one().estado == "PENDIENTE"
            assert db.scalar(select(func.count()).select_from(Ticket)) == 0
        assert calls == [("POST", "/v1/orders")]
        return

    def start(i):
        with factory() as db:
            if scenario == "native_distinct":
                return reserve(db, db.get(User, uid), oid, f"native-{i}", native_intent={"tipo":"credit_card"})
            if scenario in {"native_late", "native_resolution", "native_reconcile"} or (scenario == "mixed_products" and i):
                return reserve(db, db.get(User, uid), oid, "native-key", native_intent={"tipo":"credit_card"})
            return reserve(db, db.get(User, uid), oid, f"checkout-key-{i}")
    a, b = simultaneous(start)
    if scenario in {"mixed_products", "native_distinct"}:
        assert [a, b].count(409) == 1
        with factory() as db:
            assert db.scalar(select(func.count()).select_from(Payment)) == 1
        return
    assert a[0] == b[0] and a[1] != b[1]
    with factory() as db:
        # Simula el reinicio tras confirmar reserve y antes de guardar la respuesta.
        from app.modules.payments.checkout_routes import latest
        for _ in range(0 if scenario == "native_late" else 2):
            if scenario in {"native_resolution", "native_reconcile"}:
                from app.modules.payments.native_routes import read_payment
                assert read_payment(oid, a[0], db, db.get(User, uid)).accion == "REVISION"
                continue
            interrupted = latest(oid, db, db.get(User, uid), a[0])
            assert interrupted["estado"] == "PENDIENTE"
            assert interrupted["estado_checkout"] == "CREANDO"
            assert interrupted["checkout_url"] is None
        ref = db.get(Payment, a[0]).referencia
    verified = dict(id="ORDTST765", status="processed", status_detail="accredited",
                    currency="MXN", total_amount="20.00", total_paid_amount="20.00", country_code="MEX",
                    type="online", processing_mode="manual", integration_data={"application_id":99},
                    transactions={"payments":[dict(id="PAY765",amount="20",paid_amount="20",status="processed",
                                                   status_detail="accredited")]},
                    user_id=42, external_reference=ref, last_updated_date=datetime.now(timezone.utc).isoformat())
    resource = verified["id"]
    if scenario in {"native_late", "native_resolution", "native_reconcile"}:
        verified["processing_mode"] = "automatic"
        verified["integration_data"] = {"application_id": 199}
    if scenario in {"native_resolution", "native_reconcile"}:
        from uuid import uuid4
        from app.modules.payments import checkout, native_routes, mercado_pago

        def lookup(method, path, **kwargs):
            assert method == "GET"
            return {"data": [verified], "paging": {"total": 1}} if path == "/v1/orders" else verified

        monkeypatch.setattr(mercado_pago, "request", lookup)

        def compete(i):
            with factory() as db:
                if i:
                    apply_payment(db, resource, verified, expected_product="CHECKOUT_API")
                elif scenario == "native_reconcile":
                    checkout.reconcile_attempt(db, a[0])
                else:
                    user = db.get(User, uid)
                    ctx = native_routes.financial_context(user).contexto
                    native_routes.resolve_payment(oid, db, user, uuid4(), ctx)
                return 200

        assert simultaneous(compete) == ([409, 200] if scenario == "native_resolution" else [200, 200])
    elif scenario != "active":
        from sqlalchemy import update
        from app.modules.mobile.model import mp_attempt, quote as quotes, dispatch
        from app.modules.payments import mercado_pago
        from app.modules.sales.service import expire_sales
        if scenario == "ambiguous":
            from app.modules.payments.checkout import start as start_checkout, overview
            calls = []
            def no_match(method, path, **kwargs):
                calls.append((method, path))
                return {"data": [], "paging": {"total": 0}}
            monkeypatch.setattr(mercado_pago, "request", no_match)
            with factory() as db:
                with pytest.raises(HTTPException, match="conciliación"):
                    start_checkout(db, db.get(User, uid), oid, "recover-unknown")
            with factory() as db:
                assert overview(db, a[0])["accion"] == "REVISION"
                assert start_checkout(db, db.get(User, uid), oid, "recover-again")["accion"] == "REVISION"
            assert calls == [("GET", "/v1/orders")]
            return
        with factory() as db:
            due = datetime.now(timezone.utc) - timedelta(minutes=5)
            db.get(Payment, a[0]).fecha_vencimiento = due
            db.scalar(select(Sale)).vence_at = due
            if scenario == "delivery":
                qid = db.scalar(select(dispatch.c.cotizacion_id))
                offer = dict(db.scalar(select(quotes.c.oferta)))
                offer["modalidad"] = "DOMICILIO"
                db.execute(update(quotes).where(quotes.c.id == qid).values(oferta=offer))
            if scenario in {"legacy", "legacy_lookup"}:
                db.execute(update(mp_attempt).values(clave_orden=None, solicitud_orden=None))
                resource = "12345"
                verified = dict(id=resource, date_last_updated=verified["last_updated_date"],
                                external_reference=ref, status="approved", currency_id="MXN",
                                collector_id=42, transaction_amount="20.00")
            db.commit()
        cancellations = []
        pending_version = (datetime.now(timezone.utc)-timedelta(minutes=2)).isoformat()
        def lookup(method, path, **kwargs):
            if scenario == "legacy_lookup":
                assert method == "GET"
                if path == "/v1/payments/search":
                    return {"results":[{"id":12345,"external_reference":ref}],"paging":{"total":1}}
                assert path == "/v1/payments/12345"
                return verified
            if scenario in {"pending", "cancel_confirmed"}:
                if path == "/v1/orders":
                    return {"data":[verified], "paging":{"total":1}}
                if path.endswith("/cancel"):
                    assert method == "POST" and kwargs["idempotency_key"]
                    cancellations.append(kwargs["idempotency_key"])
                    return {}
                status = ("canceled" if cancellations else "created") if scenario == "cancel_confirmed" else "processing"
                if status == "created":
                    return dict(verified, status=status, status_detail="created",
                                total_paid_amount="0", transactions={"payments": []},
                                last_updated_date=(datetime.now(timezone.utc)-timedelta(minutes=3)).isoformat())
                return {**verified, "status":status, "status_detail":"expired" if cancellations else "processing",
                        "total_paid_amount":"0", "transactions":{"payments":[]},
                        "last_updated_date": pending_version}
            assert method == "GET"
            raise HTTPException(503, "Proveedor simulado sin confirmación")
        monkeypatch.setattr(mercado_pago, "request", lookup)
        def sweep():
            with factory() as db:
                return expire_sales(db, None, limit=1)
        if scenario != "race":
            if scenario == "manual":
                with factory() as db:
                    sale = db.scalar(select(Sale))
                    with pytest.raises(HTTPException, match="Conciliar"):
                        cancel_sale(db, db.get(User, uid), sale.id, CancelRequest(motivo="Cancelación por el cliente"))
            sweep()
            sweep()
            with factory() as db:
                if scenario == "legacy_lookup":
                    assert db.scalar(select(Sale.estado)) == "CONFIRMADA"
                    assert db.scalar(select(Payment.estado)) == "APROBADO"
                    assert db.scalar(select(func.count()).select_from(Ticket)) == 1
                    assert db.get(Inventory, ids["inventory"]).cantidad == 8
                    return
                released = scenario == "cancel_confirmed"
                assert db.scalar(select(Sale.estado)) == ("CANCELADA" if released else "PENDIENTE")
                assert db.get(Inventory, ids["inventory"]).cantidad == (10 if released else 8)
                if scenario == "cancel_confirmed":
                    assert len(cancellations) == 1
                    assert db.get(Payment, a[0]).estado == "CANCELADO"
                    assert not db.scalar(select(func.count()).select_from(Ticket))
                    return
                expected = {"pending":"EN_PROCESO"}.get(scenario, "PENDIENTE")
                assert db.get(Payment, a[0]).estado == expected
                if scenario == "sold_out":
                    # Recrear una liberación histórica de la versión previa.
                    from app.shared.commerce_models import CommercialEvent
                    sale = db.scalar(select(Sale))
                    from app.modules.orders.model import Order
                    sale.estado = "CANCELADA"
                    db.get(Order, oid).estado = "CANCELADO"
                    db.execute(update(dispatch).where(dispatch.c.pedido_id == oid).values(fase="CANCELADO"))
                    db.add(CommercialEvent(recurso="RESERVA_MP", recurso_id=a[0], anterior="ACTIVA",
                                           estado="LIBERADA", origen="SISTEMA", motivo="Histórica"))
                    db.get(Inventory, ids["inventory"]).cantidad = 0
                    db.commit()
    def deliver(i):
        with factory() as db:
            apply_payment(db, resource, verified)
            return 200
    if scenario == "race":
        swept, delivered = simultaneous(lambda i: deliver(i) if i else sweep())
        assert isinstance(swept, dict) and delivered == 200
    assert simultaneous(deliver) == [200, 200]
    with factory() as db:
        assert db.get(Payment, a[0]).estado == "APROBADO"
        if scenario in {"sold_out","delivery"}:
            assert db.scalar(select(mp_event.c.resultado)) == "APROBACION_NO_APLICABLE"
            assert db.scalar(select(Sale.estado)) == ("PENDIENTE" if scenario == "delivery" else "CANCELADA")
            assert not db.scalar(select(func.count()).select_from(Ticket))
            assert db.get(Inventory, ids["inventory"]).cantidad == ({"sold_out": 0, "delivery": 8}[scenario])
            return
        for table in (Sale, Payment, Ticket):
            assert db.scalar(select(func.count()).select_from(table)) == 1
        assert db.scalar(select(func.count()).select_from(mp_event)) == (2 if scenario == "pending" else 1)
        assert db.get(Inventory, ids["inventory"]).cantidad == 8
        moves = list(db.scalars(select(InventoryMovement).where(
            InventoryMovement.inventario_id == ids["inventory"]).order_by(InventoryMovement.id)))
        assert all(m.cantidad_nueva >= 0 for m in moves)
        assert len(moves) == 1


@pytest.mark.parametrize("same_key", [False, True])
def test_sales_race_and_idempotency(commerce_pg, same_key):
    factory, ids, actors = commerce_pg

    def run(i):
        with factory() as db:
            actor = db.get(User, actors[0] if same_key else actors[i])
            return create_sale(
                db, actor, data(ids, 7), "same-key" if same_key else f"race-key-{i}"
            ).id

    results = simultaneous(run)
    if same_key:
        assert results[0] == results[1] and results[0] != 409
    else:
        assert results.count(409) == 1
    with factory() as db:
        assert db.get(Inventory, ids["inventory"]).cantidad == 3
        assert db.scalar(select(func.count()).select_from(Sale)) == 1
        assert db.scalar(select(func.count()).select_from(InventoryMovement)) == 1


def test_payment_registration_race(commerce_pg):
    factory, ids, actors = commerce_pg
    with factory() as db:
        sale = create_sale(db, db.get(User, actors[0]), data(ids), "sale-test-key")

    def run(i):
        with factory() as db:
            return create_payment(
                db,
                db.get(User, actors[i]),
                PaymentCreate(venta_id=sale.id, metodo="EFECTIVO", monto=20),
                f"payment-key-{i}",
            ).id

    results = simultaneous(run)
    assert results.count(409) == 1
    with factory() as db:
        assert db.scalar(select(func.count()).select_from(Payment)) == 1


def test_duplicate_confirmation_race(commerce_pg):
    factory, ids, actors = commerce_pg
    with factory() as db:
        actor = db.get(User, actors[0])
        sale = create_sale(db, actor, data(ids), "sale-test-key")
        payment = create_payment(
            db,
            actor,
            PaymentCreate(venta_id=sale.id, metodo="EFECTIVO", monto=20),
            "payment-key",
        )

    def run(i):
        with factory() as db:
            transition_payment(
                db,
                db.get(User, actors[i]),
                payment.id,
                PaymentTransition(estado="APROBADO", motivo="Verificación manual"),
            )
            return 200

    assert sorted(simultaneous(run)) == [200, 409]
    with factory() as db:
        assert db.get(Inventory, ids["inventory"]).cantidad == 8
        assert db.get(Sale, sale.id).estado == "CONFIRMADA"


def test_cancel_confirm_race_is_consistent(commerce_pg):
    factory, ids, actors = commerce_pg
    with factory() as db:
        actor = db.get(User, actors[0])
        sale = create_sale(db, actor, data(ids), "sale-test-key")
        payment = create_payment(
            db,
            actor,
            PaymentCreate(venta_id=sale.id, metodo="EFECTIVO", monto=20),
            "payment-key",
        )

    def run(i):
        with factory() as db:
            if i:
                cancel_sale(
                    db,
                    db.get(User, actors[i]),
                    sale.id,
                    CancelRequest(motivo="Cancelar reserva"),
                )
            else:
                transition_payment(
                    db,
                    db.get(User, actors[i]),
                    payment.id,
                    PaymentTransition(estado="APROBADO", motivo="Verificación manual"),
                )
            return 200

    results = simultaneous(run)
    assert results.count(200) == 1
    with factory() as db:
        sale = db.get(Sale, sale.id)
        payment = db.get(Payment, payment.id)
        if sale.estado == "CANCELADA":
            assert (
                payment.estado == "CANCELADO"
                and db.get(Inventory, ids["inventory"]).cantidad == 10
            )
        else:
            assert (
                sale.estado == "CONFIRMADA"
                and payment.estado == "APROBADO"
                and db.get(Inventory, ids["inventory"]).cantidad == 8
            )


def test_two_cancellations_restore_once(commerce_pg):
    factory, ids, actors = commerce_pg
    with factory() as db:
        sale = create_sale(db, db.get(User, actors[0]), data(ids), "sale-test-key")

    def run(i):
        with factory() as db:
            # Deliberately preload: locks must refresh identity-map state.
            db.get(Sale, sale.id)
            cancel_sale(
                db,
                db.get(User, actors[i]),
                sale.id,
                CancelRequest(motivo="Cancelación simultánea"),
            )
            return 200

    assert sorted(simultaneous(run)) == [200, 409]
    with factory() as db:
        assert db.get(Inventory, ids["inventory"]).cantidad == 10


def test_real_postgres_timezone_grouping(commerce_pg):
    factory, ids, actors = commerce_pg
    with factory() as db:
        actor = db.get(User, actors[0])
        sale = create_sale(db, actor, data(ids), "sale-test-key")
        payment = create_payment(
            db,
            actor,
            PaymentCreate(venta_id=sale.id, metodo="EFECTIVO", monto=20),
            "payment-key",
        )
        transition_payment(
            db,
            actor,
            payment.id,
            PaymentTransition(estado="APROBADO", motivo="Pago verificado"),
        )
        row = db.get(Sale, sale.id)
        row.fecha = datetime(2026, 1, 1, 2, tzinfo=timezone.utc)
        db.commit()
        dates = DateFilters(
            desde=datetime(2025, 12, 30, tzinfo=timezone.utc),
            hasta=datetime(2026, 1, 2, tzinfo=timezone.utc),
        )
        for group, prefix in [
            ("dia", "2025-12-31"),
            ("mes", "2025-12-01"),
            ("anio", "2025-01-01"),
        ]:
            result = sales_totals(db, dates, None, group, "America/Merida", 100, 0)
            assert result[0]["grupo"].startswith(prefix) and result[0][
                "total"
            ] == Decimal("20")


@pytest.mark.parametrize("replay", [True, False])
def test_pos_simultaneous_last_unit(commerce_pg, replay):
    from app.modules.pos.schemas import Checkout
    from app.modules.pos.service import checkout
    from app.modules.pos.model import ledger
    from app.modules.tickets.model import Ticket

    factory, ids, actors = commerce_pg
    with factory.begin() as db:
        db.get(Inventory, ids["inventory"]).cantidad = 1

    def charge(i):
        i = 0 if replay else i
        with factory() as db:
            body = Checkout(
                sesion_id=ids["shifts"][i],
                metodo="EFECTIVO",
                efectivo_recibido=20,
                compra={"productos": [{"producto_id": ids["product"], "cantidad": 1}]},
            )
            return checkout(db, db.get(User, actors[i]), body, f"concurrente-{i}").id

    results = simultaneous(charge)
    if replay:
        assert len(set(results)) == 1 and 409 not in results
    else:
        assert results.count(409) == 1
    with factory() as db:
        for model in [Payment, Ticket, Sale, InventoryMovement, ledger]:
            assert db.scalar(select(func.count()).select_from(model)) == 1
        assert db.get(Inventory, ids["inventory"]).cantidad == 0


def test_pos_close_versus_checkout(commerce_pg):
    from app.modules.pos.schemas import Checkout, Count
    from app.modules.pos.service import checkout, close_shift
    from app.modules.pos.model import shift

    factory, ids, actors = commerce_pg
    sid = ids["shifts"][0]

    def operation(i):
        with factory() as db:
            actor = db.get(User, actors[0])
            if i:
                close_shift(db, actor, sid, Count(contado=100))
            else:
                body = Checkout(
                    sesion_id=sid,
                    metodo="EFECTIVO",
                    efectivo_recibido=10,
                    compra={
                        "productos": [{"producto_id": ids["product"], "cantidad": 1}]
                    },
                )
                checkout(db, actor, body, "venta-al-cierre")
            return 200

    result = simultaneous(operation)
    assert result[1] == 200
    with factory() as db:
        count = db.scalar(select(func.count()).select_from(Sale))
        assert count == (1 if result[0] == 200 else 0)
        assert (
            db.scalar(select(shift.c.esperado_cierre).where(shift.c.id == sid))
            == 100 + count * 10
        )


def test_pos_refund_race(commerce_pg):
    from app.modules.pos.schemas import Checkout, Refund
    from app.modules.pos.service import checkout, return_items
    from app.modules.pos.model import refund

    factory, ids, actors = commerce_pg
    sid = ids["shifts"][0]
    products = [{"producto_id": ids["product"], "cantidad": 1}]
    with factory() as db:
        res = checkout(
            db,
            db.get(User, actors[0]),
            Checkout(
                sesion_id=sid,
                compra={"productos": products},
                metodo="EFECTIVO",
                efectivo_recibido=10,
            ),
            "venta-de-prueba",
        )
        vid = res.venta.id

    def operation(i):
        with factory() as db:
            return_items(
                db,
                db.get(User, ids["admin"]),
                vid,
                Refund(
                    sesion_id=ids["shifts"][i], productos=products, motivo="Reembolso"
                ),
                f"devolucion-{i}",
            )
            return 200

    assert sorted(simultaneous(operation)) == [200, 409]
    with factory() as db:
        assert db.scalar(select(func.count()).select_from(refund)) == 1
        assert db.get(Inventory, ids["inventory"]).cantidad == 9


@pytest.mark.parametrize("compete_pos", [True, False])
def test_reserva_movil_compite_sin_sobreventa(commerce_pg, compete_pos):
    from app.modules.customers.model import Customer
    from app.modules.orders.model import Order
    from app.modules.mobile.service import estimate, checkout as mobile_checkout
    from app.modules.mobile.schemas import QuoteRequest, Confirm
    from app.modules.pos.schemas import Checkout
    from app.modules.pos.service import checkout

    factory, ids, actors = commerce_pg
    products = [{"producto_id": ids["product"], "cantidad": 1}]
    with factory() as db:
        db.execute(text("INSERT INTO roles(id) VALUES (3)"))
        customer = User(
            rol_id=3,
            nombre="Cliente",
            apellido="Prueba",
            email="local@example.org",
            password_hash="!",
            activo=True,
        )
        db.add(customer)
        db.flush()
        uid = customer.id
        db.get(Customer, ids["customer"]).usuario_id = uid
        db.get(Inventory, ids["inventory"]).cantidad = 1
        db.add(PaymentMethod(codigo="SPEI", nombre="Transferencia", activo=True))
        db.commit()
        q = estimate(
            db,
            customer,
            QuoteRequest(
                modalidad="RECOGIDA", sucursal_id=ids["branch"], productos=products
            ),
            None,
        )

    def run(i):
        with factory() as db:
            if compete_pos and i:
                payload = Checkout(
                    sesion_id=ids["shifts"][0],
                    compra={"productos": products},
                    metodo="EFECTIVO",
                    efectivo_recibido=20,
                )
                checkout(db, db.get(User, actors[0]), payload, "pos-concurrente")
            else:
                mobile_checkout(
                    db,
                    db.get(User, uid),
                    Confirm(cotizacion_id=q["cotizacion_id"]),
                    "movil-concurrente",
                )
            return 200

    results = simultaneous(run)
    assert sorted(results) == ([200, 409] if compete_pos else [200, 200])
    with factory() as db:
        assert db.get(Inventory, ids["inventory"]).cantidad == 0
        assert db.scalar(select(func.count()).select_from(Sale)) == 1
        assert db.scalar(select(func.count()).select_from(InventoryMovement)) == 1


def test_aperturas_concurrentes(commerce_pg):
    from app.modules.pos.model import shift, register
    from app.modules.pos.service import open_shift
    from app.modules.pos.schemas import Open
    from sqlalchemy import delete

    factory, ids, actors = commerce_pg
    with factory.begin() as db:
        db.execute(delete(shift))
        bid = db.scalar(select(register.c.id).order_by(register.c.id))

    def attempt(index):
        with factory() as db:
            open_shift(db, db.get(User, actors[index]), Open(caja_id=bid, fondo=100))
            return 201

    assert sorted(simultaneous(attempt)) == [201, 409]


def test_expiracion_automatica_concurrente(commerce_pg):
    from datetime import timedelta
    from app.modules.sales.service import expire_sales
    from app.shared.commerce import utcnow
    from app.shared.commerce_models import CommercialEvent

    factory, ids, actors = commerce_pg
    with factory() as db:
        sale = create_sale(db, db.get(User, actors[0]), data(ids), "expira-concurrente")
        db.get(Sale, sale.id).vence_at = utcnow() - timedelta(minutes=1)
        db.commit()

    def attempt(index):
        with factory() as db:
            return expire_sales(db, None, limit=1)["ventas_canceladas"]

    assert sorted(map(len, simultaneous(attempt))) == [0, 1]
    with factory() as db:
        assert db.get(Inventory, ids["inventory"]).cantidad == 10
        ev = db.scalar(
            select(CommercialEvent).where(CommercialEvent.origen == "SISTEMA")
        )
        assert ev.usuario_id is None and ev.estado == "CANCELADA"


def test_revocacion_y_checkout(commerce_pg):
    from app.modules.pos.model import access
    from app.modules.pos.schemas import Checkout
    from app.modules.pos.service import checkout

    factory, ids, actors = commerce_pg
    uid = actors[0]
    body = Checkout(
        sesion_id=ids["shifts"][0],
        metodo="EFECTIVO",
        efectivo_recibido=20,
        compra={"productos": [{"producto_id": ids["product"], "cantidad": 1}]},
    )

    def attempt(index):
        with factory() as db:
            if index:
                user = db.scalar(select(User).where(User.id == uid).with_for_update())
                db.execute(
                    access.update()
                    .where(access.c.usuario_id == uid)
                    .values(vender=False)
                )
                user.session_version += 1
                db.commit()
                return 204
            checkout(db, db.get(User, uid), body, "revocacion-caja")
            return 201

    results = simultaneous(attempt)
    assert results[1] == 204 and results[0] in (201, 401, 403)
    with factory() as db:
        with pytest.raises(HTTPException) as denied:
            checkout(db, db.get(User, uid), body, "revocacion-caja")
        assert denied.value.status_code == 403
        assert db.get(Inventory, ids["inventory"]).cantidad == (
            9 if results[0] == 201 else 10
        )


def test_interrupted_sweep_releases_locks_and_resumes(commerce_pg, monkeypatch):
    from app.modules.sales import service
    from scripts.expire_mobile_reservations import _sweep

    factory, ids, actors = commerce_pg
    with factory() as db:
        sales = [create_sale(db, db.get(User, actors[0]), data(ids), f"sweep-resume-{i}")
                 for i in range(3)]
        for sale in sales:
            db.get(Sale, sale.id).vence_at = datetime.now(timezone.utc) - timedelta(minutes=1)
        db.commit()
    cutoff = sales[0].id
    move = service.move_stock

    def interrupt(*args, **kwargs):
        move(*args, **kwargs)
        if kwargs["resource_id"] == sales[2].id:
            raise RuntimeError("interrupted")

    with factory() as failed:
        with monkeypatch.context() as changes:
            changes.setattr(service, "move_stock", interrupt)
            with pytest.raises(RuntimeError, match="interrupted"):
                _sweep(failed, cutoff, 25)
        assert not failed.in_transaction()
        with factory() as other:
            other.execute(text("SET LOCAL lock_timeout = '2s'"))
            assert list(other.scalars(select(Sale.estado).order_by(Sale.id).with_for_update(nowait=True))) == [
                "PENDIENTE", "CANCELADA", "PENDIENTE"]
            assert other.scalar(select(Inventory.cantidad).with_for_update(nowait=True)) == 6
            assert _sweep(other, cutoff, 25)["canceladas"] == 1
            assert _sweep(other, cutoff, 25)["revisadas"] == 0
            assert other.get(Inventory, ids["inventory"]).cantidad == 8
            assert other.scalar(select(func.count()).select_from(InventoryMovement)) == 5
