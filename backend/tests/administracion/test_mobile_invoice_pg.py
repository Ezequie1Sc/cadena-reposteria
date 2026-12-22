"""Dos solicitudes simultáneas de una venta en PostgreSQL local."""
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier

from fastapi import HTTPException
from sqlalchemy import select

from app.modules.customers.model import Customer
from app.modules.invoices.model import Invoice
from app.modules.invoices.schemas import InvoiceCreate
from app.modules.invoices.service import create_invoice
from app.modules.orders.model import Order
from app.modules.payments.model import Payment, PaymentMethod
from app.modules.sales.model import Sale
from app.modules.users.model import User


def test_single_request_for_paid_order(factory):
    with factory.begin() as db:
        customer = Customer(usuario_id=3, nombre="Ana", apellido="Pérez")
        db.add(customer)
        db.flush()
        order = Order(numero_pedido="PED-FISCAL", cliente_id=customer.id, sucursal_id=1,
                      estado="ENTREGADO", subtotal=60, total=60)
        db.add(order)
        db.flush()
        sale = Sale(numero_venta="VEN-FISCAL", cliente_id=customer.id, sucursal_id=1,
                    pedido_id=order.id, tipo="EN_LINEA", estado="CONFIRMADA", subtotal=60, total=60)
        db.add(sale)
        method = db.scalar(select(PaymentMethod).where(PaymentMethod.codigo == "SPEI"))
        if method is None:
            method = PaymentMethod(codigo="SPEI", nombre="Transferencia")
            db.add(method)
        db.flush()
        db.add(Payment(venta_id=sale.id, metodo_pago_id=method.id, monto=60, estado="APROBADO"))
        data = InvoiceCreate(venta_id=sale.id, cliente_id=customer.id, rfc="XAXX010101000",
                             razon_social="Ana Pérez", uso_cfdi="G03", codigo_postal_fiscal="01234",
                             regimen_fiscal="616", tipo_persona="FISICA", direccion_fiscal="Calle 10",
                             email_fiscal="ana@example.com")

    barrier = Barrier(2)

    def request(key):
        with factory() as db:
            actor = db.get(User, 3)
            barrier.wait(timeout=10)
            try:
                create_invoice(db, actor, data, key)
                return 201
            except HTTPException as exc:
                return exc.status_code

    with ThreadPoolExecutor(2) as pool:
        assert sorted(pool.map(request, ["factura-uno", "factura-dos"])) == [201, 409]
    with factory() as db:
        invoice = db.scalars(select(Invoice).where(Invoice.venta_id == data.venta_id)).one()
        assert invoice.estado == "PENDIENTE" and invoice.uuid is None
