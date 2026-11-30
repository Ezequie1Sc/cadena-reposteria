"""Modelo SQLAlchemy de usuarios."""

from datetime import datetime

from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Identity,
    Index,
    Integer,
    String,
    Text,
    func,
    true,
)

from sqlalchemy.orm import Mapped, mapped_column

from app.db.session import Base


class User(Base):
    """Usuario del sistema de gestión de repostería."""

    __tablename__ = "usuarios"

    __table_args__ = (
        CheckConstraint("username IS NOT NULL OR email IS NOT NULL", name="ck_usuario_identificador"),
        CheckConstraint("NOT activo OR password_hash IS NOT NULL", name="ck_usuario_activo_hash"),
        CheckConstraint("session_version >= 0", name="ck_usuario_session_version"),
        Index("uq_usuario_username", "username", unique=True),
    )

    id: Mapped[int] = mapped_column(
        BigInteger().with_variant(Integer, "sqlite"),
        Identity(always=True),
        primary_key=True,
    )

    rol_id: Mapped[int] = mapped_column(
        BigInteger().with_variant(Integer, "sqlite"),
        ForeignKey(
            "roles.id",
            name="usuarios_rol_id_fkey",
        ),
        nullable=False,
    )

    nombre: Mapped[str] = mapped_column(
        String(100),
        nullable=False,
    )

    apellido: Mapped[str] = mapped_column(
        String(100),
        nullable=False,
    )

    username: Mapped[str | None] = mapped_column(String(50), nullable=True)

    email: Mapped[str | None] = mapped_column(
        String(254),
        nullable=True,
        unique=True,
    )

    password_hash: Mapped[str | None] = mapped_column(
        Text,
        nullable=True,
    )

    session_version: Mapped[int] = mapped_column(Integer, nullable=False, default=0, server_default="0")

    telefono: Mapped[str | None] = mapped_column(
        String(20),
        nullable=True,
    )

    activo: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        default=True,
        server_default=true(),
    )

    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    )

    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )