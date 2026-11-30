"""Esquemas Pydantic para el módulo de usuarios."""

from datetime import datetime

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    field_validator,
)


from app.modules.auth.identity import NewPassword, validate_email


class UserBase(BaseModel):
    """Campos comunes de un usuario."""
    model_config = ConfigDict(extra="forbid")


    rol_id: int = Field(gt=0)

    nombre: str = Field(
        min_length=1,
        max_length=100,
    )

    apellido: str = Field(
        min_length=1,
        max_length=100,
    )

    email: str = Field(
        min_length=3,
        max_length=254,
    )

    telefono: str | None = Field(
        default=None,
        max_length=20,
    )

    @field_validator("nombre", "apellido")
    @classmethod
    def normalize_name(cls, value: str) -> str:
        """Elimina espacios innecesarios."""

        value = value.strip()

        if not value:
            raise ValueError("Este campo no puede estar vacío.")

        return value

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        """Valida y normaliza el correo."""

        return validate_email(value)

    @field_validator("telefono")
    @classmethod
    def normalize_phone(
        cls,
        value: str | None,
    ) -> str | None:
        """Normaliza el teléfono opcional."""

        if value is None:
            return None

        value = value.strip()

        return value or None


class UserCreate(UserBase):
    """Datos necesarios para crear un usuario."""

    password: NewPassword


class UserUpdate(BaseModel):
    """Campos opcionales para actualizar un usuario."""
    model_config = ConfigDict(extra="forbid")


    rol_id: int | None = Field(
        default=None,
        gt=0,
    )

    nombre: str | None = Field(
        default=None,
        min_length=1,
        max_length=100,
    )

    apellido: str | None = Field(
        default=None,
        min_length=1,
        max_length=100,
    )

    email: str | None = Field(
        default=None,
        min_length=3,
        max_length=254,
    )

    telefono: str | None = Field(
        default=None,
        max_length=20,
    )

    password: NewPassword | None = None

    @field_validator("nombre", "apellido")
    @classmethod
    def normalize_name(cls, value: str | None) -> str | None:
        if value is None:
            return None

        value = value.strip()

        if not value:
            raise ValueError("Este campo no puede estar vacío.")

        return value

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str | None) -> str | None:
        if value is None:
            return None

        return validate_email(value)

    @field_validator("telefono")
    @classmethod
    def normalize_phone(
        cls,
        value: str | None,
    ) -> str | None:
        if value is None:
            return None

        value = value.strip()

        return value or None


class UserResponse(BaseModel):
    """Representación pública de un usuario."""

    model_config = ConfigDict(from_attributes=True)

    id: int
    rol_id: int
    nombre: str
    apellido: str
    email: str | None
    username: str | None = None
    telefono: str | None
    activo: bool
    created_at: datetime
    updated_at: datetime