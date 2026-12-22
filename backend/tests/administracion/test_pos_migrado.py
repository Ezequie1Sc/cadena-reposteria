"""Transacción completa y comprobaciones SQL contra una BD migrada con Alembic."""

from decimal import Decimal
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError
import pytest
from app.modules.pos.service import (
    checkout,
    open_shift,
    close_shift,
    return_items,
    register_box,
)
from app.modules.pos.schemas import Checkout, Open, RegisterCreate, Count, Refund
from app.modules.users.model import User


def test_cash_on_migrated_database(factory):
    with factory.begin() as db:
        pid = db.scalar(
            text("""INSERT INTO productos(categoria_id,nombre,sku,precio,codigo_barras)
                    VALUES (1,'Pastel','PROD-POS',169,'1234567890123') RETURNING id""")
        )
        db.execute(
            text(
                "INSERT INTO inventarios(producto_id,sucursal_id,cantidad) VALUES (:pid,1,3)"
            ),
            {"pid": pid},
        )
        db.execute(
            text(
                "INSERT INTO metodos_pago(codigo,nombre) VALUES('EFECTIVO','Efectivo') ON CONFLICT DO NOTHING"
            )
        )
    with factory() as db:
        actor = db.get(User, 2)
        box = register_box(db, RegisterCreate(sucursal_id=1, nombre="Caja de prueba"))
        sid = open_shift(db, actor, Open(caja_id=box["id"], fondo=100))["id"]
        body = Checkout(
            sesion_id=sid,
            metodo="EFECTIVO",
            efectivo_recibido=500,
            compra={"productos": [{"producto_id": pid, "cantidad": 2}]},
        )
        ticket = checkout(db, actor, body, "migracion-venta-001")
        assert ticket.cambio == 162 and ticket.venta.total == 338
        admin = db.get(User, 1)
        dev = Refund(
            sesion_id=sid,
            motivo="Producto dañado",
            productos=[{"producto_id": pid, "cantidad": 1}],
        )
        assert (
            return_items(db, admin, ticket.venta.id, dev, "devolucion-parcial")[
                "importe"
            ]
            == 169
        )
        assert close_shift(db, actor, sid, Count(contado=269))["diferencia"] == 0
    with pytest.raises(IntegrityError), factory.begin() as db:
        db.execute(
            text("""INSERT INTO gestion_interna.movimientos_caja
        (sesion_id,usuario_id,tipo,importe) VALUES(:sid,1,'INGRESO',100)"""),
            {"sid": sid},
        )
    with factory() as db:
        assert (
            db.scalar(
                text("SELECT cantidad FROM inventarios WHERE producto_id=:pid"),
                {"pid": pid},
            )
            == 1
        )
        assert (
            db.scalar(text("SELECT version_num FROM alembic_version")) == "d39000100001"
        )


def test_competing_charges_on_edited_cart(factory):
    from concurrent.futures import ThreadPoolExecutor
    from threading import Barrier
    from fastapi import HTTPException
    from app.modules.pos.schemas import Basket
    from app.modules.pos.service import hold

    with factory.begin() as db:
        pid = db.scalar(text("""INSERT INTO productos(categoria_id,nombre,sku,precio,codigo_barras)
            VALUES (1,'Pan','PROD-HELD',15,'9876543210001') RETURNING id"""))
        db.execute(text("INSERT INTO inventarios(producto_id,sucursal_id,cantidad) VALUES (:pid,1,5)"),
                   {"pid": pid})
        db.execute(text("INSERT INTO metodos_pago(codigo,nombre) VALUES('EFECTIVO','Efectivo') ON CONFLICT DO NOTHING"))
        counts = {table: db.scalar(text(f"SELECT count(*) FROM {table}"))
                  for table in ("ventas", "tickets", "movimientos_inventario", "pagos")}
    with factory() as db:
        actor = db.get(User, 2)
        box = register_box(db, RegisterCreate(sucursal_id=1, nombre="Pausas"))
        sid = open_shift(db, actor, Open(caja_id=box["id"], fondo=0))["id"]
        original = Basket(productos=[dict(producto_id=pid, cantidad=1)])
        cid = hold(db, actor, sid, original, "pausa-concurrente")["id"]
        body = Checkout(sesion_id=sid, carrito_id=cid, metodo="EFECTIVO",
                        efectivo_recibido=30, total_esperado=30,
                        edicion=dict(productos=[dict(producto_id=pid, cantidad=2)]))
    barrier = Barrier(2)

    def attempt(key):
        with factory() as db:
            actor = db.get(User, 2)
            barrier.wait(timeout=10)
            try:
                checkout(db, actor, body, key)
                return 201
            except HTTPException as exc:
                return exc.status_code

    with ThreadPoolExecutor(2) as pool:
        assert sorted(pool.map(attempt, ["cobro-primero", "cobro-segundo"])) == [201, 409]
    with factory() as db:
        for table, before in counts.items():
            assert db.scalar(text(f"SELECT count(*) FROM {table}")) == before + 1
        assert db.scalar(text("SELECT cantidad FROM inventarios WHERE producto_id=:pid"), {"pid": pid}) == 3
        assert close_shift(db, db.get(User, 2), sid, Count(contado=30))["diferencia"] == 0
