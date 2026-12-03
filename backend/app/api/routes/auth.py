"""Endpoints de autenticación y registro de usuarios."""

from typing import Annotated, Literal
import logging

from fastapi import APIRouter, Depends, HTTPException, Request, Response, status
from pydantic import AliasChoices, BaseModel, ConfigDict, Field, model_validator
from sqlalchemy import select
from app.core.auth import CurrentUser, authentication_error
from app.core.security import hash_password, verify_password
from app.modules.auth.identity import NewPassword
from app.modules.auth.audit import record_event
from app.modules.auth.credentials import consume_code, invalidate_codes
from app.modules.auth.profile import SessionProfile, ProfilePatch, build_profile
from app.modules.users.model import User
from sqlalchemy.orm import Session

from app.core.login import login_user
from app.core.rate_limit import (
    SessionFactory,
    enforce_credential_rate_limit,
    enforce_login_rate_limit,
    enforce_registration_rate_limit,
)
from app.db.session import SessionLocal, get_db
from app.modules.auth.registration_schemas import (
    CustomerRegistrationRequest,
    CustomerRegistrationResponse,
)
from app.modules.auth.registration_service import (
    customer_registration_service,
)


router = APIRouter(
    prefix="/auth",
    tags=["Autenticación"],
)


class LoginRequest(BaseModel):
    """Credenciales para iniciar sesión."""

    model_config = ConfigDict(extra="forbid")

    identifier: str | None = Field(default=None, min_length=1, max_length=254)
    email: str | None = Field(default=None, min_length=1, max_length=254)
    password: str = Field(min_length=1, max_length=128, repr=False)

    @model_validator(mode="after")
    def check_identifier(self):
        if not (self.identifier or self.email):
            raise ValueError("Indica tu username o correo")
        if (
            self.identifier
            and self.email
            and self.identifier.strip().lower() != self.email.strip().lower()
        ):
            raise ValueError("Los identificadores no coinciden")
        return self


class TokenResponse(BaseModel):
    """Token JWT de autenticación."""

    access_token: str
    token_type: Literal["bearer"] = "bearer"
    perfil: SessionProfile | None = None


DbSession = Annotated[
    Session,
    Depends(get_db),
]


def get_rate_limit_session_factory() -> SessionFactory:
    """Proporciona una fábrica de sesiones para los contadores."""

    return SessionLocal


RateLimitSessionFactory = Annotated[
    SessionFactory,
    Depends(get_rate_limit_session_factory),
]


@router.post(
    "/login",
    response_model=TokenResponse,
    response_model_exclude_unset=True,
    summary="Iniciar sesión",
    description=(
        "Valida las credenciales del usuario y devuelve un token JWT "
        "de acceso. Aplica límites de solicitudes por IP y correo."
    ),
    responses={
        401: {
            "description": (
                "Credenciales incorrectas o cuenta no autorizada para iniciar sesión"
            )
        },
        422: {"description": "Datos de entrada inválidos"},
        429: {
            "description": (
                "Demasiadas solicitudes de autenticación. "
                "Incluye la cabecera Retry-After."
            )
        },
    },
)
def login(
    credentials: LoginRequest,
    response: Response,
    request: Request,
    db: DbSession,
    rate_limit_session_factory: RateLimitSessionFactory,
) -> TokenResponse:
    """Autentica al usuario después de comprobar los límites."""

    identifier = credentials.identifier or credentials.email
    enforce_login_rate_limit(
        request=request,
        email=identifier,
        session_factory=rate_limit_session_factory,
    )

    try:
        result = login_user(db, email=identifier, password=credentials.password)
    except HTTPException:
        logging.getLogger(__name__).info("Intento de autenticación rechazado")
        raise

    response.headers["Cache-Control"] = "no-store"
    if credentials.identifier is not None:
        return TokenResponse(
            access_token=result.access_token,
            token_type=result.token_type,
            perfil=build_profile(db, result.user),
        )
    return TokenResponse(access_token=result.access_token, token_type=result.token_type)


@router.post(
    "/register",
    response_model=CustomerRegistrationResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar cliente",
    description=(
        "Permite crear una cuenta de cliente sin autenticación previa. "
        "Asigna automáticamente el rol Cliente, almacena la contraseña "
        "mediante Argon2id y limita las solicitudes por IP."
    ),
    responses={
        409: {
            "description": ("Ya existe un usuario con el correo electrónico indicado")
        },
        422: {"description": "Datos de registro inválidos"},
        429: {
            "description": (
                "Demasiadas solicitudes de registro. Incluye la cabecera Retry-After."
            )
        },
        503: {
            "description": (
                "El registro no está disponible porque el rol "
                "Cliente no existe o está inactivo"
            )
        },
    },
)
def register_customer(
    data: CustomerRegistrationRequest,
    request: Request,
    db: DbSession,
    rate_limit_session_factory: RateLimitSessionFactory,
) -> CustomerRegistrationResponse:
    """Registra una cuenta de cliente con protección por IP."""

    enforce_registration_rate_limit(
        request=request,
        session_factory=rate_limit_session_factory,
    )

    return customer_registration_service.register_customer(
        db=db,
        data=data,
    )


@router.get("/me", response_model=SessionProfile)
def session_profile(db: DbSession, actor: CurrentUser, request: Request):
    return build_profile(db, actor, getattr(request.state, "employee_context", None))


def lock_current_user(db: Session, actor: User) -> User:
    # Valida otra vez la versión tras esperar el bloqueo de una operación sensible.
    version = actor.session_version
    current = db.scalar(
        select(User)
        .where(User.id == actor.id)
        .with_for_update()
        .execution_options(populate_existing=True)
    )
    if not current or not current.activo or current.session_version != version:
        raise authentication_error()
    return current


@router.patch("/me", response_model=SessionProfile)
def update_profile(data: ProfilePatch, db: DbSession, actor: CurrentUser):
    user = lock_current_user(db, actor)
    for key, value in data.model_dump(exclude_unset=True).items():
        setattr(user, key, value)
    record_event(db, user.id, user.id, "PERFIL_ACTUALIZADO")
    profile = build_profile(db, user)
    db.commit()
    return profile


class CodeRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    identifier: str = Field(
        min_length=1,
        max_length=254,
        validation_alias=AliasChoices("username", "identifier"),
    )
    codigo: str = Field(min_length=1, max_length=128, repr=False)
    password: NewPassword = Field(repr=False)


@router.post("/activar-cuenta", status_code=204)
def activate_account(
    data: CodeRequest,
    request: Request,
    db: DbSession,
    rate_limit_session_factory: RateLimitSessionFactory,
):
    enforce_credential_rate_limit(
        request, data.identifier, "activar", rate_limit_session_factory
    )
    consume_code(db, data.identifier, data.codigo, data.password, "ACTIVACION")


@router.post("/restablecer-contrasena", status_code=204)
def reset_password(
    data: CodeRequest,
    request: Request,
    db: DbSession,
    rate_limit_session_factory: RateLimitSessionFactory,
):
    enforce_credential_rate_limit(
        request, data.identifier, "restablecer", rate_limit_session_factory
    )
    consume_code(db, data.identifier, data.codigo, data.password, "RESTABLECIMIENTO")


class PasswordChange(BaseModel):
    model_config = ConfigDict(extra="forbid")
    password_actual: str = Field(min_length=1, max_length=128, repr=False)
    password: NewPassword = Field(repr=False)


@router.post("/cambiar-contrasena", status_code=204)
def change_password(
    data: PasswordChange,
    request: Request,
    db: DbSession,
    actor: CurrentUser,
    rate_limit_session_factory: RateLimitSessionFactory,
):
    enforce_credential_rate_limit(
        request, str(actor.id), "cambiar", rate_limit_session_factory
    )
    user = lock_current_user(db, actor)
    if not verify_password(data.password_actual, user.password_hash):
        raise HTTPException(400, "No se pudo validar la contraseña actual")
    invalidate_codes(db, user)
    user.password_hash = hash_password(data.password)
    user.session_version += 1
    record_event(db, user.id, user.id, "CONTRASENA_CAMBIADA")
    db.commit()


@router.post("/logout", status_code=204)
def logout(db: DbSession, actor: CurrentUser):
    user = lock_current_user(db, actor)
    user.session_version += 1
    record_event(db, user.id, user.id, "CIERRE_SESIONES")
    db.commit()
