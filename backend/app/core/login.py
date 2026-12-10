
"""Servicio de autenticación mediante correo y contraseña."""

from dataclasses import dataclass
from secrets import token_hex

from argon2.exceptions import VerificationError
from fastapi import HTTPException, status
from sqlalchemy import select, update
from sqlalchemy.orm import Session

from app.core.auth import validate_active_role
from app.core.jwt import create_access_token
from app.core.security import verify_password, hash_password, password_needs_rehash
from app.modules.users.model import User
from app.modules.users.repository import user_repository


# Perform comparable Argon2 work for unknown accounts; this is not a credential.
_DUMMY_PASSWORD_HASH = hash_password(token_hex(32))

@dataclass(frozen=True)
class LoginResult:
    """Resultado de una autenticación exitosa."""

    access_token: str
    user: User
    token_type: str = "bearer"


def invalid_credentials() -> HTTPException:
    """Genera una respuesta uniforme de autenticación fallida."""

    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Correo electrónico o contraseña incorrectos",
        headers={"WWW-Authenticate": "Bearer"},
    )


def authenticate_user(
    db: Session,
    *,
    email: str,
    password: str,
) -> User:
    """
    Autentica un usuario mediante correo y contraseña.

    Comprueba las credenciales y que tanto la cuenta
    como su rol se encuentren activos.

    No revela al cliente si una cuenta existe,
    está desactivada o tiene un rol inválido.
    """

    normalized_email = email.strip().lower()

    if not normalized_email or not password:
        raise invalid_credentials()

    user = (user_repository.get_by_email(db, normalized_email)
            if "@" in normalized_email else
            db.scalar(select(User).where(User.username == normalized_email)))

    if user is None or user.password_hash in (None, "!federated"):
        verify_password(password, _DUMMY_PASSWORD_HASH)
        raise invalid_credentials()

    try:
        password_is_valid = verify_password(
            password,
            user.password_hash,
        )
    except (VerificationError, ValueError):
        raise invalid_credentials() from None

    if not password_is_valid:
        raise invalid_credentials()

    if not user.activo:
        raise invalid_credentials()

    try:
        validate_active_role(db, user.rol_id)
        from app.modules.administracion.access import check_employee_session
        check_employee_session(db, user)
    except HTTPException:
        raise invalid_credentials() from None

    if password_needs_rehash(user.password_hash):
        changed = db.execute(update(User).where(
            User.id == user.id, User.password_hash == user.password_hash,
            User.session_version == user.session_version, User.activo.is_(True),
        ).values(password_hash=hash_password(password)))
        if not changed.rowcount:
            raise invalid_credentials()
        db.commit()
    return user


def login_user(
    db: Session,
    *,
    email: str,
    password: str,
) -> LoginResult:
    """Autentica al usuario y genera su token JWT de acceso."""

    user = authenticate_user(
        db,
        email=email,
        password=password,
    )

    access_token = create_access_token(user.id, session_version=user.session_version)

    return LoginResult(
        access_token=access_token,
        user=user,
    )
