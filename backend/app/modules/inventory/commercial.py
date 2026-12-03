"""Reservas comerciales reutilizando el repositorio y sus bloqueos ordenados."""

from fastapi import HTTPException
from sqlalchemy import select
from app.modules.products.model import Product
from app.modules.inventory.model import Inventory, InventoryMovement
from app.modules.inventory.repository import inventory_repository as repository
from app.shared.commerce import money


def price_lines(db, items):
    lines = []
    products = {
        p.id: p
        for p in db.scalars(
            select(Product)
            .where(Product.id.in_([i.producto_id for i in items]))
            .order_by(Product.id)
            .with_for_update(read=True)
            .execution_options(populate_existing=True)
        )
    }
    for item in items:
        product = products.get(item.producto_id)
        if product is None:
            raise HTTPException(404, "Producto no encontrado")
        if not product.activo:
            raise HTTPException(409, "Producto inactivo")
        price = money(product.precio)
        lines.append(
            dict(
                producto_id=product.id,
                cantidad=item.cantidad,
                precio_unitario=price,
                descuento=money(0),
                subtotal=money(price * item.cantidad),
                producto_nombre=product.nombre,
                producto_sku=product.sku,
            )
        )
    return lines


def move_stock(db, branch_id, lines, *, restore, resource, resource_id, actor_id):
    quantities = {line.producto_id: line.cantidad for line in lines}
    inventories = list(
        db.scalars(
            select(Inventory)
            .where(
                Inventory.sucursal_id == branch_id,
                Inventory.producto_id.in_(quantities),
            )
            .order_by(Inventory.id)
            .with_for_update()
            .execution_options(populate_existing=True)
        )
    )
    if len(inventories) != len(quantities):
        raise HTTPException(409, "Falta inventario de un producto")
    for inv in inventories:
        qty = quantities[inv.producto_id]
        if not restore and not inv.asignado:
            raise HTTPException(409, "Producto no asignado a la sucursal")
        if not restore and inv.cantidad < qty:
            raise HTTPException(409, "Inventario insuficiente")
        if restore and inv.cantidad + qty > 2147483647:
            raise HTTPException(409, "Existencias fuera de rango")
        inv.cantidad += qty if restore else -qty
        db.add(
            InventoryMovement(
                inventario_id=inv.id,
                tipo="ENTRADA" if restore else "VENTA",
                cantidad=qty,
                cantidad_anterior=inv.cantidad + (-qty if restore else qty),
                cantidad_nueva=inv.cantidad,
                motivo="Cancelación comercial" if restore else "Reserva por venta",
                referencia_tipo=resource,
                referencia_id=resource_id,
                usuario_id=actor_id,
            )
        )
    db.flush()
