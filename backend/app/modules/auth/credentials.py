"""Emisión y consumo transaccional de credenciales de entrega personal."""
import hashlib
import hmac
import secrets
from datetime import datetime, timedelta, timezone
from typing import Literal

from fastapi import HTTPException
from sqlalchemy import delete, func, select
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.roles import RoleID, catalog_role_active
from app.core.security import hash_password
from app.modules.auth.access_model import AccessCredential
from app.modules.auth.audit import record_event
from app.modules.branches.model import Branch
from app.modules.employees.model import Employee
from app.modules.users.model import User


Purpose = Literal["ACTIVACION", "RESTABLECIMIENTO"]


def _digest(uid: int, purpose: Purpose, code: str) -> str:
    message = f"dg/staff-code/v1/{uid}/{purpose}/{code}".encode()
    return hmac.new(settings.jwt_secret_key.encode(), message, hashlib.sha256).hexdigest()


def invalidate_codes(db: Session, user: User) -> None:
    db.execute(delete(AccessCredential).where(AccessCredential.usuario_id == user.id))


def issue_code(db: Session, user: User, purpose: Purpose) -> dict:
    """El llamador bloquea al usuario y confirma toda la operación antes de responder."""
    if purpose not in {"ACTIVACION", "RESTABLECIMIENTO"}:
        raise ValueError("Propósito inválido")
    now = datetime.now(timezone.utc)
    duration = (timedelta(hours=settings.activacion_horas) if purpose == "ACTIVACION"
                else timedelta(minutes=settings.restablecimiento_minutos))
    raw = secrets.token_hex(16).upper()
    code = "-".join(raw[i:i + 4] for i in range(0, len(raw), 4))
    invalidate_codes(db, user)
    db.add(AccessCredential(usuario_id=user.id, proposito=purpose.lower(),
                            codigo_hash=_digest(user.id, purpose, code),
                            creado=now, vence=now + duration, intentos=0))
    return {"codigo": code, "expira_en": now + duration}


def consume_code(db: Session, identifier: str, code: str, password: str, purpose: Purpose) -> None:
    identifier = identifier.strip().lower()
    column = func.lower(User.email) if "@" in identifier and purpose == "RESTABLECIMIENTO" else User.username
    user = db.scalar(select(User).where(column == identifier).with_for_update())
    error = HTTPException(400, "Credencial inválida o vencida")
    if user is None or user.rol_id not in {RoleID.ADMINISTRADOR, RoleID.EMPLEADO}:
        raise error
    pending = not user.activo and user.password_hash is None
    if not (pending if purpose == "ACTIVACION" else user.activo and user.password_hash):
        raise error
    credential = db.get(AccessCredential, user.id, with_for_update=True)
    now = datetime.now(timezone.utc)
    if credential is None or credential.proposito != purpose.lower() or credential.usado is not None:
        raise error
    expiry = credential.vence
    if expiry.tzinfo is None:  # SQLite devuelve una fecha UTC sin offset.
        expiry = expiry.replace(tzinfo=timezone.utc)
    if expiry <= now or credential.intentos >= settings.codigo_max_intentos:
        raise error
    if not hmac.compare_digest(credential.codigo_hash, _digest(user.id, purpose, code.strip().upper())):
        credential.intentos += 1
        if credential.intentos >= settings.codigo_max_intentos:
            record_event(db, None, user.id, "CODIGO_BLOQUEADO")
        db.commit()
        raise error

    if not catalog_role_active(db, user.rol_id, lock=True):
        raise error
    if user.rol_id == RoleID.EMPLEADO:
        employee = db.scalar(select(Employee).join(Branch).where(
            Employee.usuario_id == user.id, Branch.activo.is_(True)
        ).with_for_update())
        if employee is None or (purpose == "RESTABLECIMIENTO" and not employee.activo):
            raise error
        employee.activo = True

    user.password_hash = hash_password(password)
    user.activo = True
    user.session_version += 1
    credential.usado = now
    record_event(db, user.id, user.id, "CUENTA_ACTIVADA" if pending else "CONTRASENA_RESTABLECIDA")
    db.commit()
