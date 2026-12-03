"""Contrato administrativo compartido para operadores del sistema."""

from datetime import datetime
from typing import Annotated, Literal

from pydantic import (
    AfterValidator,
    AliasChoices,
    BaseModel,
    ConfigDict,
    EmailStr,
    Field,
    model_validator,
)

from app.modules.auth.identity import normalize_username, normalize_email

Name = Annotated[str, Field(min_length=1, max_length=100)]
Phone = Annotated[str, Field(min_length=10, max_length=20)]
Email = Annotated[EmailStr, AfterValidator(normalize_email)]
Username = Annotated[str, AfterValidator(normalize_username)]
State = Literal["PENDIENTE_ACTIVACION", "ACTIVO", "SUSPENDIDO", "BAJA"]
Surname = Field(validation_alias=AliasChoices("apellido", "apellidos"))


class Input(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)


class AdminCreate(Input):
    nombre: Name
    apellido: Name = Surname
    username: Username
    email: Email | None = None
    telefono: Phone | None = None


Permiso = Literal["vender", "operar_caja", "gestionar_pedidos", "repartir"]


class EmployeeCreate(AdminCreate):
    permisos: set[Permiso] = Field(default_factory=set)
    puesto: Name
    sucursal_id: int = Field(gt=0)


class AdminPatch(Input):
    nombre: Name | None = None
    apellido: Name | None = Field(
        default=None, validation_alias=AliasChoices("apellido", "apellidos")
    )
    email: Email | None = None
    telefono: Phone | None = None

    @model_validator(mode="after")
    def check_changes(self):
        if not self.model_fields_set:
            raise ValueError("Se requiere al menos un cambio")
        for field in self.model_fields_set - {"email", "telefono"}:
            if getattr(self, field) is None:
                raise ValueError("Un campo obligatorio no puede ser nulo")
        return self


class EmployeePatch(AdminPatch):
    permisos: set[Permiso] | None = None
    puesto: Name | None = None
    sucursal_id: int | None = Field(default=None, gt=0)


class Account(BaseModel):
    usuario_id: int
    rol: Literal["ADMINISTRADOR", "EMPLEADO"]
    permisos: list[str] = []
    estado: State
    username: str | None
    nombre: str
    apellido: str
    email: str | None
    telefono: str | None
    empleado_id: int | None
    numero_empleado: str | None
    puesto: str | None
    sucursal_id: int | None


class AccountList(BaseModel):
    total: int
    items: list[Account]


class PersonalCode(BaseModel):
    codigo: str
    expira_en: datetime


class Activation(Account):
    activacion: PersonalCode


class Recovery(Account):
    restablecimiento: PersonalCode
