"""Inserta únicamente códigos ausentes, conservando métodos deshabilitados."""

from sqlalchemy.dialects.postgresql import insert
from app.db.session import SessionLocal
from app.modules.payments.model import PaymentMethod


def initialize(db):
    values = [
        dict(codigo=k, nombre=v, activo=True)
        for k, v in (("EFECTIVO", "Efectivo"), ("TARJETA", "Tarjeta"), ("SPEI", "SPEI"))
    ]
    return db.execute(
        insert(PaymentMethod.__table__)
        .values(values)
        .on_conflict_do_nothing(index_elements=["codigo"])
    ).rowcount


if __name__ == "__main__":
    with SessionLocal.begin() as db:
        print("Métodos añadidos:", initialize(db))
