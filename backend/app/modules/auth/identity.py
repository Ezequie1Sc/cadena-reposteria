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


def validate_new_password(value: str) -> str:
    if not 15 <= len(value) <= 128:
        raise ValueError("La contraseña debe contener entre 15 y 128 caracteres")
    folded = value.strip().casefold()
    if (len(set(folded)) < 3 or folded in _COMMON
            or re.fullmatch(r"(password|contraseña|admin|qwerty)[\d\W_]*", folded)):
        raise ValueError("Elige una contraseña menos común")
    return value


NewPassword = Annotated[str, Field(min_length=15, max_length=128), AfterValidator(validate_new_password)]
