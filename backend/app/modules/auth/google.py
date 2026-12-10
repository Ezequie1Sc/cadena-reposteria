"""Validación OIDC de Google para credenciales obtenidas por el SDK móvil."""
import jwt
from datetime import datetime, timedelta, timezone
from hashlib import sha256
from secrets import token_urlsafe
from fastapi import HTTPException
from pydantic import BaseModel, EmailStr, Field, ValidationError
from sqlalchemy import DateTime, ForeignKey, String, delete, func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Mapped, mapped_column

from app.core.config import settings
from app.modules.auth.access_model import PrivateBase
from app.modules.auth.audit import record_event
from app.modules.auth.registration_service import CUSTOMER_ROLE_ID, customer_registration_service
from app.modules.customers.model import Customer
from app.modules.users.model import User
from app.modules.users.repository import user_repository


class GoogleIdentity(PrivateBase):
    __tablename__ = "identidades_google"
    sub: Mapped[str] = mapped_column(String(255), primary_key=True)
    usuario_id: Mapped[int] = mapped_column(ForeignKey(User.id, ondelete="CASCADE"), unique=True)


class GoogleChallenge(PrivateBase):
    __tablename__ = "desafios_google"
    digest: Mapped[str] = mapped_column(String(64), primary_key=True)
    vence: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)


def challenge(db):
    if not settings.google_client_ids:
        raise HTTPException(503, "Google no está configurado")
    nonce = token_urlsafe(32)
    db.execute(delete(GoogleChallenge).where(GoogleChallenge.vence <= func.now()))
    db.add(GoogleChallenge(digest=sha256(nonce.encode()).hexdigest(),
                           vence=datetime.now(timezone.utc) + timedelta(minutes=5)))
    db.commit()
    return nonce


class IdentityClaims(BaseModel):
    sub: str = Field(min_length=1, max_length=255)
    email: EmailStr
    given_name: str = Field(default="", max_length=100)
    family_name: str = Field(default="", max_length=100)
    nonce: str | None = Field(default=None, min_length=1, max_length=128)


keys = jwt.PyJWKClient("https://www.googleapis.com/oauth2/v3/certs", timeout=4)


def verify(token):
    if not settings.google_client_ids:
        raise HTTPException(503, "Google no está configurado")
    try:
        if jwt.get_unverified_header(token).get("alg") != "RS256":
            raise ValueError
        key = keys.get_signing_key_from_jwt(token)
        claims = jwt.decode(token, key.key, algorithms=["RS256"], audience=settings.google_client_ids,
            issuer=["accounts.google.com", "https://accounts.google.com"],
            options={"require": ["iat", "exp", "sub", "email", "aud", "iss"]})
        if claims.get("email_verified") is not True or not isinstance(claims["aud"], str):
            raise ValueError
        if ("azp" in claims and claims["azp"] != claims["aud"]
                and claims["azp"] not in settings.google_presenter_ids):
            raise ValueError
        return IdentityClaims.model_validate(claims)
    except jwt.PyJWKClientConnectionError:
        raise HTTPException(503, "Google temporalmente no disponible") from None
    except (jwt.PyJWTError, ValidationError, ValueError, TypeError, OverflowError):
        raise HTTPException(401, "Credencial de Google inválida") from None


def resolve(db, claims, actor=None):
    if claims.nonce is not None:
        consumed = db.execute(delete(GoogleChallenge).where(
            GoogleChallenge.digest == sha256(claims.nonce.encode()).hexdigest(), GoogleChallenge.vence > func.now()))
        if consumed.rowcount != 1:
            raise HTTPException(401, "Desafío de Google inválido o expirado")
    elif settings.google_require_nonce:
        raise HTTPException(401, "La credencial requiere un desafío de Google")
    email = str(claims.email).lower()
    customer_registration_service._validate_customer_role(db)
    identity = db.get(GoogleIdentity, claims.sub)
    if identity:
        user = db.get(User, identity.usuario_id)
        if (not user or not user.activo or user.rol_id != CUSTOMER_ROLE_ID
                or (actor is not None and user.id != actor.id)):
            raise HTTPException(403, "Cuenta no disponible")
        if db.scalar(select(Customer.activo).where(Customer.usuario_id == user.id)) is not True:
            raise HTTPException(403, "Perfil de cliente inactivo")
        return user
    try:
        if actor is None:
            customer_registration_service._validate_unique_email(db, email)
            user = user_repository.create(db, rol_id=CUSTOMER_ROLE_ID, nombre=claims.given_name,
                apellido=claims.family_name, email=email, password_hash="!federated")
            db.add(Customer(usuario_id=user.id, nombre=user.nombre, apellido=user.apellido, email=email))
        else:
            if actor.rol_id != CUSTOMER_ROLE_ID or (actor.email or "").lower() != email:
                raise HTTPException(403, "Vinculación no autorizada")
            if db.scalar(select(Customer.activo).where(Customer.usuario_id == actor.id)) is not True:
                raise HTTPException(403, "Perfil de cliente inactivo")
            user = actor
        db.add(GoogleIdentity(sub=claims.sub, usuario_id=user.id))
        record_event(db, user.id if actor is not None else None, user.id,
                     "GOOGLE_VINCULADO" if actor is not None else "REGISTRO_GOOGLE")
        db.flush()
        return user
    except IntegrityError:
        db.rollback()
        raise HTTPException(409, "Conflicto de identidad") from None
