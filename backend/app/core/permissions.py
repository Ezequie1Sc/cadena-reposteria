"""Autorización basada en roles para endpoints protegidos."""

import logging

from app.core.roles import RoleID
from typing import Annotated

from fastapi import Request, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.auth import CurrentUser, DbSession, authentication_error
from app.modules.users.model import User


def require_roles(*allowed_roles: RoleID):
    """
    Crea una dependencia que permite únicamente
    los roles indicados.

    La autenticación y el estado activo del usuario
    y su rol se verifican mediante CurrentUser.
    """

    if not allowed_roles:
        raise ValueError("Debe especificarse al menos un rol permitido")

    allowed_role_ids = frozenset(int(role) for role in allowed_roles)

    def check_permissions(
        current_user: CurrentUser,
    ) -> User:
        """Comprueba que el usuario tenga un rol autorizado."""

        if current_user.rol_id not in allowed_role_ids:
            logging.getLogger(__name__).warning(
                "RBAC_DENEGADO actor_id=%s rol_id=%s",
                current_user.id,
                current_user.rol_id,
            )
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=("No tienes permisos para realizar esta operación"),
            )

        return current_user

    return check_permissions


# ============================================================
# DEPENDENCIAS REUTILIZABLES
# ============================================================


AdminUser = Annotated[
    User,
    Depends(require_roles(RoleID.ADMINISTRADOR)),
]

StaffUser = Annotated[
    User,
    Depends(
        require_roles(
            RoleID.ADMINISTRADOR,
            RoleID.EMPLEADO,
        )
    ),
]


def employee_branch_id(db: Session, actor: User, *, lock: bool = True) -> int | None:
    """Conserva la asignación vigente hasta que finaliza la operación comercial."""
    if actor.rol_id == RoleID.ADMINISTRADOR:
        return None
    if actor.rol_id != RoleID.EMPLEADO:
        raise HTTPException(status_code=403, detail="Operación no autorizada")
    from app.modules.employees.model import Employee
    from app.modules.branches.model import Branch

    assignment = (
        select(Employee.sucursal_id)
        .join(Branch, Branch.id == Employee.sucursal_id)
        .where(
            Employee.usuario_id == actor.id,
            Employee.activo.is_(True),
            Branch.activo.is_(True),
        )
    )
    if lock:
        # Mismo orden que la reasignación administrativa: usuario y después empleado.
        identity = (
            select(User.id)
            .where(
                User.id == actor.id,
                User.activo.is_(True),
                User.rol_id == RoleID.EMPLEADO,
                User.session_version == actor.session_version,
            )
            .with_for_update(read=True)
        )
        if db.scalar(identity) is None:
            raise authentication_error()
        assignment = assignment.with_for_update(read=True)
    branch_id = db.scalar(assignment)
    if branch_id is None:
        raise HTTPException(
            status_code=403, detail="Se requiere una asignación activa de sucursal"
        )
    return branch_id


def scope_branch(db: Session, actor: User, requested: int | None) -> int | None:
    branch_id = employee_branch_id(db, actor)
    if branch_id is not None and requested is not None and requested != branch_id:
        raise HTTPException(status_code=403, detail="No tienes acceso a esta sucursal")
    return branch_id if branch_id is not None else requested


def require_inventory_access(db: Session, actor: User, inventory_id: int) -> None:
    branch_id = employee_branch_id(db, actor)
    if branch_id is None:
        return
    from app.modules.inventory.model import Inventory

    resource_branch = db.scalar(
        select(Inventory.sucursal_id).where(Inventory.id == inventory_id)
    )
    if resource_branch is None:
        raise HTTPException(status_code=404, detail="Inventario no encontrado")
    if resource_branch != branch_id:
        raise HTTPException(status_code=403, detail="No tienes acceso a esta sucursal")


def require_order_access(
    db: Session, actor: User, *, order_id: int | None = None, number: str | None = None
) -> None:
    branch_id = employee_branch_id(db, actor)
    if branch_id is None:
        return
    from app.modules.orders.model import Order

    condition = (
        Order.id == order_id if order_id is not None else Order.numero_pedido == number
    )
    resource_branch = db.scalar(select(Order.sucursal_id).where(condition))
    if resource_branch is None:
        raise HTTPException(status_code=404, detail="Pedido no encontrado")
    if resource_branch != branch_id:
        raise HTTPException(status_code=403, detail="No tienes acceso a esta sucursal")


def require_customer_access(
    db: Session, actor: User, customer_id: int, *, changes: set[str] | None = None
) -> None:
    if actor.rol_id == RoleID.ADMINISTRADOR:
        return
    if actor.rol_id != RoleID.CLIENTE:
        raise HTTPException(status_code=403, detail="Operación no autorizada")
    if changes is not None and not changes <= {
        "nombre",
        "apellido",
        "email",
        "telefono",
        "fecha_nacimiento",
    }:
        raise HTTPException(
            status_code=403, detail="No puedes modificar la vinculación de la cuenta"
        )
    from app.modules.customers.model import Customer

    owned = db.scalar(
        select(Customer.id)
        .where(
            Customer.id == customer_id,
            Customer.usuario_id == actor.id,
            Customer.activo.is_(True),
        )
        .with_for_update(read=changes is None)
    )
    if owned is None:
        raise HTTPException(status_code=403, detail="No tienes acceso a este cliente")


def operational_permission(*permissions):
    def check(actor: CurrentUser, request: Request, db: DbSession):
        if actor.rol_id == RoleID.EMPLEADO:
            from app.modules.staff.service import granted, access_row

            if request.method in {"GET", "HEAD"}:
                row = request.state.employee_context
            else:
                employee_branch_id(db, actor)
                row = access_row(actor)
            if not set(permissions).intersection(granted(row)):
                raise HTTPException(403, "Permiso operativo insuficiente")
        return actor

    return Depends(check)
