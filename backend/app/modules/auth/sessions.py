"""Sesiones por dispositivo con rotación de secretos opacos."""
from datetime import datetime, timedelta, timezone
from hashlib import sha256
from secrets import token_urlsafe
from uuid import uuid4

from fastapi import HTTPException
from sqlalchemy import DateTime, ForeignKey, String, func, select
from sqlalchemy.orm import Mapped, mapped_column

from app.core.config import settings
from app.core.jwt import create_access_token
from app.modules.auth.access_model import PrivateBase
from app.modules.auth.audit import record_event
from app.modules.users.model import User


class DeviceSession(PrivateBase):
    __tablename__ = "sesiones_usuario"
    id: Mapped[str] = mapped_column(String(36), primary_key=True)
    usuario_id: Mapped[int] = mapped_column(ForeignKey(User.id, ondelete="CASCADE"), index=True)
    version: Mapped[int]
    creada: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    ultima_actividad: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    vence: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    revocada: Mapped[bool] = mapped_column(default=False)


class RefreshSecret(PrivateBase):
    __tablename__ = "tokens_renovacion"
    digest: Mapped[str] = mapped_column(String(64), primary_key=True)
    sesion_id: Mapped[str] = mapped_column(ForeignKey(DeviceSession.id, ondelete="CASCADE"), index=True)
    usado: Mapped[bool] = mapped_column(default=False)


def active(session, user):
    return (session is not None and user is not None and session.usuario_id == user.id
            and not session.revocada and session.version == user.session_version and user.activo
            and session.vence.replace(tzinfo=session.vence.tzinfo or timezone.utc) > datetime.now(timezone.utc))


def issue(db, user, session=None):
    if session is None:
        session = DeviceSession(id=str(uuid4()), usuario_id=user.id, version=user.session_version,
            vence=datetime.now(timezone.utc) + timedelta(days=settings.refresh_token_days))
        db.add(session)
        db.flush()
    secret = token_urlsafe(48)
    session.ultima_actividad = datetime.now(timezone.utc)
    db.add(RefreshSecret(digest=sha256(secret.encode()).hexdigest(), sesion_id=session.id))
    token = create_access_token(user.id, session_version=session.version, session_id=session.id)
    db.commit()
    return dict(access_token=token, refresh_token=secret, token_type="bearer", session_id=session.id)


def rotate(db, secret):
    from app.core.auth import validate_active_role
    from app.core.roles import RoleID
    from app.modules.customers.model import Customer
    from app.modules.administracion.access import check_employee_session

    digest = sha256(secret.encode()).hexdigest()
    sid = db.scalar(select(RefreshSecret.sesion_id).where(RefreshSecret.digest == digest))
    invalid = HTTPException(401, "Sesión inválida o expirada")
    if sid is None:
        raise invalid
    session = db.scalar(select(DeviceSession).where(DeviceSession.id == sid).with_for_update())
    row = db.get(RefreshSecret, digest, populate_existing=True)
    if session is None or row is None:
        raise invalid
    user = db.get(User, session.usuario_id)
    if not active(session, user):
        raise invalid
    if (user.rol_id == RoleID.CLIENTE
            and db.scalar(select(Customer.activo).where(Customer.usuario_id == user.id)) is False):
        raise invalid
    if row.usado:
        session.revocada = True
        record_event(db, None, user.id, "REUSO_REFRESH")
        db.commit()
        raise invalid
    validate_active_role(db, user.rol_id)
    check_employee_session(db, user)
    row.usado = True
    return issue(db, user, session)
