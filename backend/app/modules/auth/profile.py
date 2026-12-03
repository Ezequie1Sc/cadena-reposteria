from typing import Annotated

from fastapi import HTTPException
from pydantic import BaseModel, ConfigDict, Field, StringConstraints, model_validator
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.roles import RoleID
from app.modules.customers.model import Customer
from app.modules.employees.model import Employee
from app.modules.users.model import User


class SessionProfile(BaseModel):
    id: int
    permisos: list[str] = []
    rol_id: int
    rol: str
    nombre: str
    apellido: str
    username: str | None
    email: str | None
    telefono: str | None
    activo: bool
    estado: str
    cliente_id: int | None
    empleado_id: int | None
    numero_empleado: str | None
    puesto: str | None
    sucursal_id: int | None


Name = Annotated[
    str, StringConstraints(strip_whitespace=True, min_length=1, max_length=100)
]


class ProfilePatch(BaseModel):
    model_config = ConfigDict(extra="forbid")
    nombre: Name | None = None
    apellido: Name | None = None
    telefono: str | None = Field(default=None, max_length=20)

    @model_validator(mode="after")
    def valid_patch(self):
        if not self.model_fields_set or any(
            getattr(self, k) is None for k in self.model_fields_set - {"telefono"}
        ):
            raise ValueError("Se requieren datos personales válidos")
        if self.telefono:
            self.telefono = self.telefono.strip() or None
        return self


def build_profile(db: Session, actor: User, employee_context=None) -> SessionProfile:
    customer_id = None
    employee = None
    if actor.rol_id == RoleID.CLIENTE:
        customer_id = db.scalar(
            select(Customer.id).where(
                Customer.usuario_id == actor.id, Customer.activo.is_(True)
            )
        )
    elif actor.rol_id == RoleID.EMPLEADO:
        employee = (
            employee_context[0]
            if employee_context is not None
            else db.scalar(
                select(Employee).where(
                    Employee.usuario_id == actor.id, Employee.activo.is_(True)
                )
            )
        )
        if employee is None:
            raise HTTPException(403, "Se requiere una asignación activa de sucursal")
    from app.modules.staff.service import access_row

    grants = (
        employee_context
        if employee_context is not None
        else (access_row(actor) if employee else None)
    )
    from app.modules.staff.service import granted

    permissions = granted(grants) if employee else []
    return SessionProfile(
        permisos=permissions,
        id=actor.id,
        rol_id=actor.rol_id,
        rol=RoleID(actor.rol_id).name,
        nombre=actor.nombre,
        apellido=actor.apellido,
        username=actor.username,
        email=actor.email,
        telefono=actor.telefono,
        activo=actor.activo,
        estado="ACTIVO",
        cliente_id=customer_id,
        empleado_id=employee.id if employee else None,
        numero_empleado=employee.numero_empleado if employee else None,
        puesto=employee.puesto if employee else None,
        sucursal_id=employee.sucursal_id if employee else None,
    )
