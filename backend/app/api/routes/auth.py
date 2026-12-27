"""Endpoints de autenticación y registro de usuarios."""

from typing import Annotated, Literal
from datetime import datetime
import logging

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Request, Response, status
from pydantic import AliasChoices, BaseModel, ConfigDict, Field, model_validator
from sqlalchemy import select, update
from app.core.roles import RoleID
from app.modules.customers.model import Customer
from app.core.auth import CurrentUser, authentication_error
from app.core.security import hash_password, verify_password
from app.modules.auth.identity import (
    AnyAccountNewPassword,
    NewPassword,
    password_min_length_for_role,
)
from app.modules.auth.audit import record_event
from app.core.config import settings
from app.modules.auth import customer_codes, google, sessions
from app.modules.auth.credentials import consume_code, invalidate_codes
from app.modules.auth.profile import SessionProfile, ProfilePatch, build_profile
from app.modules.users.model import User
from sqlalchemy.orm import Session

from app.core.login import login_user
from app.core.rate_limit import (
    SessionFactory,
    enforce_credential_rate_limit,
    enforce_login_rate_limit,
    enforce_exchange_rate_limit,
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
    persistent_session: bool = False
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
    refresh_token: str | None = Field(default=None, repr=False)
    session_id: str | None = None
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
    if credentials.persistent_session:
        lock_current_user(db, result.user)
        profile = build_profile(db, result.user) if credentials.identifier else None
        return TokenResponse(**sessions.issue(db, result.user), perfil=profile)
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
    changes = data.model_dump(exclude_unset=True)
    for key, value in changes.items():
        setattr(user, key, value)
    if user.rol_id == RoleID.CLIENTE:
        db.execute(update(Customer).where(Customer.usuario_id == user.id).values(**changes))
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
    # Validación base (8-128 + contraseñas comunes); el mínimo por rol se
    # aplica en el handler sobre la cuenta autenticada, nunca por el cliente.
    password: AnyAccountNewPassword = Field(repr=False)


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
    min_length = password_min_length_for_role(user.rol_id)
    if len(data.password) < min_length:
        raise HTTPException(
            422, f"La contraseña debe contener entre {min_length} y 128 caracteres"
        )
    if not verify_password(data.password_actual, user.password_hash):
        raise HTTPException(400, "No se pudo validar la contraseña actual")
    invalidate_codes(db, user)
    user.password_hash = hash_password(data.password)
    user.session_version += 1
    record_event(db, user.id, user.id, "CONTRASENA_CAMBIADA")
    db.commit()


class GoogleRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    id_token: str = Field(min_length=1, max_length=8192, repr=False)


class GoogleLinkRequest(GoogleRequest):
    password: str = Field(min_length=1, max_length=128, repr=False)


def customer_limit(request, email, operation, factory, *, sending=False):
    if settings.app_env == "production":
        raise HTTPException(404, "No disponible")
    enforce_credential_rate_limit(request, email, operation, factory, sending=sending)


@router.post("/clientes/solicitar-codigo", status_code=202)
def request_code(data: customer_codes.RequestCode, request: Request, response: Response,
                 db: DbSession, rate_limit_session_factory: RateLimitSessionFactory, tasks: BackgroundTasks):
    customer_limit(request, data.email, "cliente_envio", rate_limit_session_factory, sending=True)
    response.headers["Cache-Control"] = "no-store"
    customer_codes.issue(db, data, tasks)
    return {"mensaje": "Si corresponde, recibirás un código por correo."}


@router.post("/clientes/verificar-correo")
def verify_email(data: customer_codes.ConfirmCode, request: Request, response: Response,
                 db: DbSession, rate_limit_session_factory: RateLimitSessionFactory):
    customer_limit(request, data.email, "cliente_verificar", rate_limit_session_factory)
    response.headers["Cache-Control"] = "no-store"
    return customer_codes.verify(db, data)


@router.post("/clientes/restablecer-contrasena", status_code=204)
def customer_reset(data: customer_codes.Reset, request: Request,
                   db: DbSession, rate_limit_session_factory: RateLimitSessionFactory):
    customer_limit(request, data.email, "cliente_reset", rate_limit_session_factory)
    customer_codes.reset(db, data)


class GoogleChallengeResponse(BaseModel):
    web_client_id: str | None = None
    nonce: str


@router.post("/google/challenge", response_model=GoogleChallengeResponse, response_model_exclude_none=True)
def google_challenge(request: Request, response: Response, db: DbSession,
                     rate_limit_session_factory: RateLimitSessionFactory):
    enforce_exchange_rate_limit(request, "google_challenge", rate_limit_session_factory)
    response.headers["Cache-Control"] = "no-store"
    challenge = {"nonce": google.challenge(db)}
    if settings.app_env == "staging" and len(settings.google_client_ids) == 1:
        audience = settings.google_client_ids[0]
        if audience.endswith(".apps.googleusercontent.com"):
            challenge["web_client_id"] = audience
    return challenge


class RefreshRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    refresh_token: str = Field(min_length=64, max_length=64, repr=False)


@router.post("/google", response_model=TokenResponse, response_model_exclude_unset=True,
             responses={401: {"description": "ID token inválido"}, 403: {"description": "Cuenta inactiva"},
                        409: {"description": "Se requiere vinculación explícita"},
                        429: {"description": "Límite de autenticación"}, 503: {"description": "Google no disponible"}})
def google_login(data: GoogleRequest, request: Request, response: Response, db: DbSession,
                 rate_limit_session_factory: RateLimitSessionFactory):
    enforce_exchange_rate_limit(request, "google_login", rate_limit_session_factory)
    claims = google.verify(data.id_token)
    user = google.resolve(db, claims)
    response.headers["Cache-Control"] = "no-store"
    return sessions.issue(db, user)


@router.post("/google/link", status_code=204, responses={401: {"description": "Credenciales inválidas"},
             403: {"description": "Vinculación no autorizada"}, 409: {"description": "Conflicto de identidad"}})
def google_link(data: GoogleLinkRequest, request: Request, db: DbSession, actor: CurrentUser,
                rate_limit_session_factory: RateLimitSessionFactory):
    enforce_credential_rate_limit(request, str(actor.id), "google_link", rate_limit_session_factory)
    claims = google.verify(data.id_token)
    user = lock_current_user(db, actor)
    if not verify_password(data.password, user.password_hash):
        raise authentication_error()
    google.resolve(db, claims, user)
    db.commit()


@router.post("/refresh", response_model=TokenResponse, response_model_exclude_unset=True,
             responses={401: {"description": "Token inválido, expirado, revocado o reutilizado"},
                        403: {"description": "Acceso suspendido"}})
def refresh(data: RefreshRequest, request: Request, response: Response, db: DbSession,
            rate_limit_session_factory: RateLimitSessionFactory):
    enforce_exchange_rate_limit(request, "refresh_ip", rate_limit_session_factory)
    response.headers["Cache-Control"] = "no-store"
    return sessions.rotate(db, data.refresh_token)


class SessionInfo(BaseModel):
    id: str
    creada: datetime
    ultima_actividad: datetime
    vence: datetime


@router.get("/sessions", response_model=list[SessionInfo])
def list_sessions(db: DbSession, actor: CurrentUser):
    from sqlalchemy import func
    model = sessions.DeviceSession
    return db.scalars(select(model).where(model.usuario_id == actor.id,
        model.version == actor.session_version, model.revocada.is_(False), model.vence > func.now())
        .order_by(model.ultima_actividad.desc(), model.id)).all()


@router.delete("/sessions/{session_id}", status_code=204)
def revoke_session(session_id: str, db: DbSession, actor: CurrentUser):
    model = sessions.DeviceSession
    row = db.scalar(select(model).where(model.usuario_id == actor.id, model.id == session_id).with_for_update())
    if row is None:
        raise HTTPException(404, "Sesión no encontrada")
    row.revocada = True
    record_event(db, actor.id, actor.id, "SESION_REVOCADA")
    db.commit()


@router.post("/logout", status_code=204)
def logout(db: DbSession, actor: CurrentUser):
    user = lock_current_user(db, actor)
    user.session_version += 1
    record_event(db, user.id, user.id, "CIERRE_SESIONES")
    db.commit()
