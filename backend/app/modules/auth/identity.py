"""Reglas compartidas para identificadores y contraseñas nuevas."""
import re
from typing import Annotated

from pydantic import AfterValidator, Field

def validate_email(value: str) -> str:
    """Normaliza y valida un correo electrónico."""

    email = value.strip().lower()

    if (
        not email
        or len(email) > 254
        or email.count("@") != 1
    ):
        raise ValueError("El correo electrónico no es válido.")

    local, domain = email.rsplit("@", 1)

    if (
        not local
        or not domain
        or "." not in domain
        or any(char.isspace() for char in email)
    ):
        raise ValueError("El correo electrónico no es válido.")

    return email


def normalize_username(value: str) -> str:
    value = value.strip()
    if not re.fullmatch(r"[A-Za-z0-9._-]{3,50}", value, flags=re.ASCII):
        raise ValueError("El username debe contener entre 3 y 50 caracteres ASCII permitidos")
    return value.lower()


def normalize_email(value: str | None) -> str | None:
    return validate_email(value) if value is not None else None


_COMMON = {
    "passwordpassword", "password12345678", "qwertyuiopasdfgh",
    "123456789012345", "1234567890123456", "iloveyouiloveyou",
    "administrador123", "contraseña123456", "letmeinletmeinletmein",
}


# Política por tipo de cuenta: personal (administradores y empleados) exige
# 15 caracteres; clientes, 8. Ninguna exige mayúsculas, números o símbolos.
STAFF_PASSWORD_MIN_LENGTH = 15
CUSTOMER_PASSWORD_MIN_LENGTH = 8
PASSWORD_MAX_LENGTH = 128

_COMMON_SHORT = {
    "12345678", "123456789", "1234567890", "87654321", "password", "password1",
    "contraseña", "qwertyui", "qwerty123", "iloveyou", "11111111", "00000000",
    "abcd1234", "admin123", "dulcegestion", "abc12345",
}


_DIGITS_UP = "0123456789" * 13
_DIGITS_DOWN = "9876543210" * 13


def _is_digit_sequence(folded: str) -> bool:
    """Secuencias numéricas consecutivas (12345678, 987654321, 123456789012)."""
    return folded.isdigit() and (folded in _DIGITS_UP or folded in _DIGITS_DOWN)


def _validate_password(value: str, min_length: int) -> str:
    if not min_length <= len(value) <= PASSWORD_MAX_LENGTH:
        raise ValueError(
            f"La contraseña debe contener entre {min_length} y {PASSWORD_MAX_LENGTH} caracteres"
        )
    folded = value.strip().casefold()
    if (len(set(folded)) < 3 or folded in _COMMON or folded in _COMMON_SHORT
            or re.fullmatch(r"(password|contraseña|admin|qwerty)[\d\W_]*", folded)
            or _is_digit_sequence(folded)):
        raise ValueError("Elige una contraseña menos común")
    return value


def validate_new_password(value: str) -> str:
    """Política de personal (y valor por defecto): 15 a 128 caracteres."""
    return _validate_password(value, STAFF_PASSWORD_MIN_LENGTH)


def validate_customer_password(value: str) -> str:
    """Política exclusiva de clientes: 8 a 128 caracteres."""
    return _validate_password(value, CUSTOMER_PASSWORD_MIN_LENGTH)


def password_min_length_for_role(rol_id: int) -> int:
    """Mínimo aplicable a una cuenta existente. Solo el rol CLIENTE obtiene
    la política de clientes; cualquier otro rol (incluido uno desconocido)
    conserva la de personal."""
    from app.core.roles import RoleID

    return (CUSTOMER_PASSWORD_MIN_LENGTH if rol_id == RoleID.CLIENTE
            else STAFF_PASSWORD_MIN_LENGTH)


NewPassword = Annotated[str, Field(min_length=STAFF_PASSWORD_MIN_LENGTH, max_length=PASSWORD_MAX_LENGTH), AfterValidator(validate_new_password)]
CustomerNewPassword = Annotated[str, Field(min_length=CUSTOMER_PASSWORD_MIN_LENGTH, max_length=PASSWORD_MAX_LENGTH), AfterValidator(validate_customer_password)]
# Solo para rutas compartidas: el mínimo real por rol se aplica en el handler
# con password_min_length_for_role().
AnyAccountNewPassword = CustomerNewPassword
