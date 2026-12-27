"""Pruebas de posesión del correo. Ningún código ni dirección en el diario."""
import hashlib
import hmac
import logging
import secrets
from datetime import datetime, timedelta, timezone
from typing import Literal
from uuid import uuid4

import httpx
from fastapi import HTTPException
from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator
from sqlalchemy import delete, func, select, update
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert

from app.core.config import settings
from app.core.roles import RoleID, catalog_role_active
from app.core.security import hash_password
from app.modules.administracion.mail import send_resend
from app.modules.customers.model import Customer
from app.modules.users.model import User
from .access_model import CustomerCode
from .audit import record_event
from .identity import CustomerNewPassword
from .sessions import DeviceSession


class Address(BaseModel):
    model_config = ConfigDict(extra="forbid")
    email: EmailStr = Field(max_length=254, repr=False)

    @field_validator("email")
    @classmethod
    def normalize(cls, value):
        return value.strip().lower()


class RequestCode(Address):
    proposito: Literal["registro", "recuperacion"]


class ConfirmCode(Address):
    codigo: str = Field(pattern=r"^[0-9]{6}$", repr=False)


class Reset(ConfirmCode):
    password: CustomerNewPassword = Field(repr=False)


def digest(*values):
    payload = ("customer-code-v1:" + ":".join(values)).encode()
    return hmac.new(settings.jwt_secret_key.encode(), payload, hashlib.sha256).hexdigest()


def customer(db, email, *, lock=False):
    query = select(User).join(Customer, Customer.usuario_id == User.id).where(
        func.lower(User.email) == email, User.rol_id == RoleID.CLIENTE,
        User.activo, Customer.activo, User.password_hash != "!federated")
    return db.scalar(query.with_for_update() if lock else query)


def binding(user):
    return f"{user.id}/{user.session_version}" if user else "-"


def deliver(email, purpose, code):
    subject = "Verifica tu correo" if purpose == "registro" else "Restablece tu contraseña"
    try:
        result = send_resend({
            "to": [email], "subject": f"DulceGestión · {subject}",
            "text": f"{subject} con el código {code}. Vence en 10 minutos. "
                    "No lo compartas. Si no lo solicitaste, ignora este mensaje.",
        }, uuid4())
        if result.is_success and result.json().get("id"):
            return
    except (httpx.HTTPError, ValueError, AttributeError):
        pass
    logging.getLogger(__name__).warning("event=customer_mail_failed purpose=%s", purpose)


def issue(db, data, tasks):
    if not settings.resend_api_key or not settings.correo_remitente:
        raise HTTPException(503, "Correo temporalmente no disponible")
    purpose, email = data.proposito, data.email
    user = customer(db, email) if purpose == "recuperacion" else None
    now = datetime.now(timezone.utc)
    code = f"{secrets.randbelow(1000000):06d}"
    key = digest(purpose, email)
    values = dict(digest=digest(key, binding(user), code), intentos=0, verificado=False,
                  vence=now + timedelta(minutes=10))
    insert = sqlite_insert if db.get_bind().dialect.name == "sqlite" else pg_insert
    db.execute(delete(CustomerCode).where(CustomerCode.vence <= now))
    db.execute(insert(CustomerCode).values(clave=key, **values).on_conflict_do_update(
        index_elements=[CustomerCode.clave], set_=values))
    db.commit()
    if purpose == "registro" or user is not None:
        tasks.add_task(deliver, email, purpose, code)


def check(db, email, purpose, secret, *, user=None, proof=False):
    key = digest(purpose, email)
    row = db.get(CustomerCode, key, with_for_update=True, populate_existing=True)
    now = datetime.now(timezone.utc)
    invalid = HTTPException(400, "Código inválido o vencido")
    if (not row or row.verificado != proof or not secret
            or row.vence.replace(tzinfo=row.vence.tzinfo or timezone.utc) <= now
            or row.intentos >= settings.codigo_max_intentos):
        raise invalid
    if not hmac.compare_digest(row.digest, digest(key, binding(user), secret)):
        row.intentos += 1
        db.commit()
        raise invalid
    return row


def verify(db, data):
    row = check(db, data.email, "registro", data.codigo)
    token = secrets.token_hex(32)
    row.verificado = True
    row.digest = digest(row.clave, "-", token)
    row.vence = datetime.now(timezone.utc) + timedelta(minutes=5)
    db.commit()
    return {"verificacion": token}


def consume_proof(db, email, token):
    row = check(db, email, "registro", token, proof=True)
    db.delete(row)


def reset(db, data):
    user = customer(db, data.email, lock=True)
    row = check(db, data.email, "recuperacion", data.codigo, user=user)
    if user is None or not catalog_role_active(db, RoleID.CLIENTE, lock=True):
        raise HTTPException(400, "Código inválido o vencido")
    user.password_hash = hash_password(data.password)
    user.session_version += 1
    db.execute(update(DeviceSession).where(DeviceSession.usuario_id == user.id).values(revocada=True))
    db.delete(row)
    record_event(db, user.id, user.id, "CONTRASENA_RESTABLECIDA")
    db.commit()
