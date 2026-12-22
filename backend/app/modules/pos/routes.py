from fastapi import APIRouter, HTTPException, Query
from sqlalchemy import func, select

from app.core.roles import RoleID
from app.core.auth import DbSession
from app.core.permissions import AdminUser, StaffUser, scope_branch
from app.modules.categories.model import Category
from app.modules.customers.model import Customer
from app.modules.inventory.model import Inventory
from app.modules.products.model import Product
from app.modules.tickets.schemas import TicketResponse
from app.shared.commerce import Key, Limit, Offset, atomic

from . import service as svc
from .model import cart, ledger, refund, register, shift
from .schemas import (
    Assignment,
    Basket,
    CartOut,
    CartDetail,
    PosCustomer,
    CatalogItem,
    CategoryOut,
    Checkout,
    Closing,
    Count,
    Discarded,
    Movement,
    MovementOut,
    Open,
    Refund,
    RefundOut,
    RegisterCreate,
    RegisterOut,
    SessionSales,
    ShiftHistory,
    ShiftOut,
    TillBalance,
)

router = APIRouter(
    prefix="/pos",
    tags=["POS"],
    responses={
        401: {"description": "JWT ausente, temporal, revocado o inválido"},
        403: {"description": "Rol, permiso o sucursal sin acceso"},
        404: {"description": "Recurso no disponible en el ámbito autorizado"},
        409: {"description": "Conflicto de estado, saldo, stock o idempotencia"},
        503: {"description": "Fallo transitorio de base de datos"},
    },
)


def rows(db, stmt):
    return [dict(row) for row in db.execute(stmt).mappings()]


def catalog_items(branch):
    return (
        select(
            Product.id,
            Product.nombre,
            Product.sku,
            Product.codigo_barras,
            Product.precio,
            Product.categoria_id,
            Inventory.cantidad,
        )
        .join(Inventory, Inventory.producto_id == Product.id)
        .where(Inventory.sucursal_id == branch, Inventory.asignado, Product.activo)
    )


@router.get("/catalogo", response_model=list[CatalogItem])
def catalogo(
    db: DbSession,
    actor: StaffUser,
    sucursal_id: int | None = None,
    q: str = Query("", max_length=100),
    categoria_id: int | None = None,
    agotados: bool | None = None,
    limit: Limit = 50,
    offset: Offset = 0,
):
    branch = scope_branch(db, actor, sucursal_id)
    if branch is None:
        raise HTTPException(422, "Indica sucursal_id")
    stmt = catalog_items(branch)
    if q:
        stmt = stmt.where(
            Product.nombre.icontains(q, autoescape=True)
            | Product.sku.icontains(q, autoescape=True)
            | (Product.codigo_barras == q)
        )
    if categoria_id:
        stmt = stmt.where(Product.categoria_id == categoria_id)
    if agotados is not None:
        stmt = stmt.where(
            Inventory.cantidad == 0 if agotados else Inventory.cantidad > 0
        )
    return rows(
        db, stmt.order_by(Product.nombre, Product.id).offset(offset).limit(limit)
    )


@router.get("/categorias", response_model=list[CategoryOut])
def categorias(db: DbSession, actor: StaffUser, sucursal_id: int | None = None):
    branch = scope_branch(db, actor, sucursal_id)
    if branch is None:
        raise HTTPException(422, "Indica sucursal_id")
    return rows(
        db,
        select(Category.id, Category.nombre)
        .join(Product)
        .join(Inventory)
        .where(Inventory.sucursal_id == branch, Inventory.asignado, Product.activo)
        .distinct()
        .order_by(Category.nombre),
    )


@atomic
def set_assignment(db, actor, bid, pid, value):
    from app.modules.auth.audit import record_event
    from app.modules.staff.service import require_branch

    require_branch(db, bid)
    product = db.scalar(select(Product).where(Product.id == pid).with_for_update())
    if not product or (value and not product.activo):
        raise HTTPException(409, "Producto no disponible")
    inv = db.scalar(
        select(Inventory)
        .where(Inventory.sucursal_id == bid, Inventory.producto_id == pid)
        .with_for_update()
    )
    if not inv:
        if not value:
            raise HTTPException(404, "Asignación no encontrada")
        inv = Inventory(sucursal_id=bid, producto_id=pid, cantidad=0)
        db.add(inv)
    if not value and inv.cantidad:
        raise HTTPException(409, "La desasignación requiere existencias en cero")
    if not value:
        from app.modules.orders.model import Order, OrderDetail
        from app.modules.sales.model import Sale, SaleDetail

        active_order = db.scalar(
            select(Order.id)
            .join(OrderDetail)
            .where(
                Order.sucursal_id == bid,
                Order.estado.not_in(["ENTREGADO", "CANCELADO"]),
                OrderDetail.producto_id == pid,
            )
            .limit(1)
        )
        active_sale = db.scalar(
            select(Sale.id)
            .join(SaleDetail)
            .where(
                Sale.sucursal_id == bid,
                Sale.estado == "PENDIENTE",
                SaleDetail.producto_id == pid,
            )
            .limit(1)
        )
        if active_order or active_sale:
            raise HTTPException(409, "Hay reservas u operaciones pendientes")
    inv.asignado = value
    record_event(db, actor.id, actor.id, f"ASIGNACION_{bid}_{pid}_{int(value)}")
    return {"sucursal_id": bid, "producto_id": pid, "asignado": value}


@router.put("/sucursales/{bid}/productos/{pid}", response_model=Assignment)
def asignar(bid: int, pid: int, db: DbSession, actor: AdminUser):
    return set_assignment(db, actor, bid, pid, True)


@router.delete("/sucursales/{bid}/productos/{pid}", response_model=Assignment)
def desasignar(bid: int, pid: int, db: DbSession, actor: AdminUser):
    return set_assignment(db, actor, bid, pid, False)


@router.post("/cajas", status_code=201, response_model=RegisterOut)
def crear_caja(data: RegisterCreate, db: DbSession, actor: AdminUser):
    return svc.register_box(db, data)


@router.get("/cajas", response_model=list[RegisterOut])
def cajas(
    db: DbSession,
    actor: StaffUser,
    sucursal_id: int | None = None,
    limit: Limit = 50,
    offset: Offset = 0,
):
    branch = scope_branch(db, actor, sucursal_id)
    stmt = select(register)
    if branch is not None:
        stmt = stmt.where(register.c.sucursal_id == branch)
    return rows(db, stmt.order_by(register.c.id).limit(limit).offset(offset))


@router.post("/sesiones", status_code=201, response_model=ShiftOut)
def abrir(data: Open, db: DbSession, actor: StaffUser):
    return svc.open_shift(db, actor, data)


@router.get("/sesiones/activa", response_model=ShiftOut | None)
def activa(db: DbSession, actor: StaffUser):
    emp, branch = svc.operator(db, actor)
    return (
        db.execute(
            select(shift)
            .join(register)
            .where(
                shift.c.empleado_id == emp.id,
                register.c.sucursal_id == branch,
                shift.c.cierre.is_(None),
            )
        )
        .mappings()
        .first()
    )


@router.get("/sesiones", response_model=list[ShiftHistory])
def sesiones(db: DbSession, actor: StaffUser, limit: Limit = 50, offset: Offset = 0):
    stmt = select(shift, register.c.sucursal_id).join(register)
    if actor.rol_id == RoleID.EMPLEADO:
        employee, branch = svc.operator(db, actor)
        stmt = stmt.where(
            shift.c.empleado_id == employee.id, register.c.sucursal_id == branch
        )
    return rows(db, stmt.order_by(shift.c.id.desc()).offset(offset).limit(limit))


@router.get("/sesiones/{sid}/arqueo", response_model=TillBalance)
def arqueo(sid: int, db: DbSession, actor: StaffUser):
    row = svc.session_row(db, sid, actor, admin=True)
    return {"sesion_id": sid, "fondo": row["fondo"], "esperado": svc.expected(db, row)}


@router.post("/sesiones/{sid}/cerrar", response_model=Closing)
def cerrar(sid: int, data: Count, db: DbSession, actor: StaffUser):
    return svc.close_shift(db, actor, sid, data)


@router.post("/sesiones/{sid}/movimientos", response_model=MovementOut)
def mover(sid: int, data: Movement, db: DbSession, actor: StaffUser, key: Key):
    return svc.movement(db, actor, sid, data, key)


@router.get("/sesiones/{sid}/movimientos", response_model=list[MovementOut])
def historial(
    sid: int, db: DbSession, actor: StaffUser, limit: Limit = 50, offset: Offset = 0
):
    svc.session_row(db, sid, actor, admin=True, allow_closed=True)
    stmt = select(ledger).where(ledger.c.sesion_id == sid)
    return rows(db, stmt.order_by(ledger.c.id).limit(limit).offset(offset))


def customer_query():
    name = func.trim(Customer.nombre + " " + func.coalesce(Customer.apellido, ""))
    return select(Customer.id, name.label("nombre")).where(Customer.activo)


@router.get("/sesiones/{sid}/clientes", response_model=list[PosCustomer])
def buscar_clientes(sid: int, db: DbSession, actor: StaffUser, q: str = Query(min_length=2, max_length=100)):
    svc.session_row(db, sid, actor, "vender")
    term = q.strip()
    if len(term) < 2:
        return []
    stmt = customer_query()
    name = stmt.selected_columns.nombre
    return rows(db, stmt.where(
        name.icontains(term, autoescape=True) | Customer.telefono.icontains(term, autoescape=True)
        | Customer.email.icontains(term, autoescape=True)
    ).order_by(name, Customer.id).limit(15))


@router.post("/sesiones/{sid}/carritos", status_code=201, response_model=CartOut)
def guardar(sid: int, data: Basket, db: DbSession, actor: StaffUser, key: Key = None):
    return svc.hold(db, actor, sid, data, key)


@router.post("/sesiones/{sid}/carritos/{cid}/pausar", status_code=201, response_model=CartOut)
def volver_a_pausar(sid: int, cid: int, data: Basket, db: DbSession, actor: StaffUser, key: Key):
    return svc.hold(db, actor, sid, data, key, previous=cid)


@router.get("/sesiones/{sid}/carritos", response_model=list[CartOut])
def carritos(
    sid: int, db: DbSession, actor: StaffUser, limit: Limit = 50, offset: Offset = 0
):
    svc.session_row(db, sid, actor, "vender")
    return rows(
        db,
        select(cart)
        .where(cart.c.sesion_id == sid, cart.c.estado == "EN_ESPERA")
        .order_by(cart.c.id)
        .limit(limit)
        .offset(offset),
    )


@router.delete("/sesiones/{sid}/carritos/{cid}", response_model=Discarded)
def descartar(sid: int, cid: int, db: DbSession, actor: StaffUser):
    return svc.discard(db, actor, sid, cid)


@router.post("/checkout", response_model=TicketResponse, status_code=201)
def cobrar(data: Checkout, db: DbSession, actor: StaffUser, key: Key):
    return svc.checkout(db, actor, data, key)


@router.post("/ventas/{vid}/devoluciones", status_code=201, response_model=RefundOut)
def devolver(vid: int, data: Refund, db: DbSession, actor: AdminUser, key: Key):
    return svc.return_items(db, actor, vid, data, key)


@router.get("/ventas/{vid}/devoluciones", response_model=list[RefundOut])
def devoluciones(vid: int, db: DbSession, actor: StaffUser):
    from app.modules.sales.repository import get_sale

    get_sale(db, actor, vid)
    return rows(
        db, select(refund).where(refund.c.venta_id == vid).order_by(refund.c.id)
    )


@router.get("/sesiones/{sid}/resumen", response_model=SessionSales)
def resumen(sid: int, db: DbSession, actor: StaffUser):
    """Ventas y devoluciones registradas durante el turno, en MXN."""
    from sqlalchemy import func

    from app.modules.sales.model import Sale

    from .model import receipt

    svc.session_row(db, sid, actor, admin=True, allow_closed=True)
    count, gross = db.execute(
        select(func.count(), func.coalesce(func.sum(Sale.total), 0))
        .select_from(receipt)
        .join(Sale, Sale.id == receipt.c.venta_id)
        .where(receipt.c.sesion_id == sid)
    ).one()
    returned = db.scalar(
        select(func.coalesce(func.sum(refund.c.importe), 0)).where(
            refund.c.sesion_id == sid
        )
    )
    return {
        "cobros": count,
        "ventas_brutas": gross,
        "devoluciones": returned,
        "ventas_netas": gross - returned,
    }


@router.get("/sesiones/{sid}/carritos/{cid}", response_model=CartDetail)
def recuperar(sid: int, cid: int, db: DbSession, actor: StaffUser):
    session = svc.session_row(db, sid, actor, "vender")
    saved = svc.held(db, sid, cid)
    basket = Basket.model_validate(saved.contenido)
    customer = None
    if basket.cliente_id:
        customer = db.execute(customer_query().where(
            Customer.id == basket.cliente_id
        )).mappings().first()
    items = catalog_items(session["sucursal_id"]).where(
        Product.id.in_([line.producto_id for line in basket.productos])
    )
    return {**saved._mapping, "cliente": customer, "catalogo": rows(db, items)}
