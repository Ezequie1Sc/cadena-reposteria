"""Cortes civiles de Mérida en la base PostgreSQL de pruebas."""
from datetime import datetime, timezone
from decimal import Decimal

from sqlalchemy import select

from app.modules.customers.model import Customer
from app.modules.payments.model import Payment, PaymentMethod
from app.modules.reports import repository, service
from app.modules.sales.model import Sale
from app.shared.commerce import DateFilters


def test_merida_income_across_year_and_monday(factory, monkeypatch):
    with factory.begin() as db:
        customer = Customer(usuario_id=3, nombre="Ana", apellido="Pérez")
        db.add(customer)
        method = db.scalar(select(PaymentMethod).where(PaymentMethod.codigo == "SPEI"))
        if method is None:
            method = PaymentMethod(codigo="SPEI", nombre="Transferencia")
            db.add(method)
        db.flush()
        # El lunes 1 de enero de 2024 comienza a las 06:00 UTC en Mérida.
        start = datetime(2024, 1, 1, 6, tzinfo=timezone.utc)
        before = start.replace(hour=5, minute=59, second=59)
        end = start.replace(month=2)
        for i, paid in enumerate([before, start, start.replace(hour=7), end]):
            sale = Sale(numero_venta=f"VEN-REP-{i}", cliente_id=customer.id,
                        sucursal_id=1, tipo="EN_LINEA", estado="CONFIRMADA",
                        subtotal=Decimal("10.11"), total=Decimal("10.11"), fecha=before)
            db.add(sale)
            db.flush()
            db.add(Payment(venta_id=sale.id, metodo_pago_id=method.id, monto=sale.total,
                           estado="APROBADO", paid_at=paid))
        db.flush()
        tz = "America/Merida"
        for group, first in [("semana", "2023-12-25"), ("mes", "2023-12-01")]:
            rows = repository.sales_totals(db, DateFilters(desde=before, hasta=end),
                                           1, group, tz, 1, 0)
            assert rows[0]["grupo"].startswith(first)
            assert rows[0]["total_periodo"] == Decimal("30.33")
            jan = repository.sales_totals(db, DateFilters(desde=start, hasta=end),
                                          1, group, tz, 1, 0)
            assert jan[0]["grupo"].startswith("2024-01-01")
            assert jan[0]["total"] == Decimal("20.22")
        monkeypatch.setattr(service, "utcnow", lambda: start.replace(hour=8))
        summary = service.dashboard(db, 1, tz)
        assert summary["ingresos_mes"] == Decimal("20.22")
        assert summary["ventas_dia"] == 2
