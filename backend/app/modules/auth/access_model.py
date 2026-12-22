"""Tablas internas, fuera de la superficie pública de PostgREST y de la autogeneración."""

from datetime import datetime

from sqlalchemy import BigInteger, CheckConstraint, DateTime, Identity, Integer, MetaData, String, func
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column


class PrivateBase(DeclarativeBase):
    metadata = MetaData(schema="gestion_interna")


class AccessCredential(PrivateBase):
    __tablename__ = "credencial_acceso"
    __table_args__ = (
        CheckConstraint("proposito IN ('activacion','restablecimiento')"),
        CheckConstraint("intentos >= 0"),
    )

    usuario_id: Mapped[int] = mapped_column(BigInteger, primary_key=True, autoincrement=False)
    proposito: Mapped[str] = mapped_column(String, nullable=False)
    codigo_hash: Mapped[str] = mapped_column(String, nullable=False)
    creado: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    vence: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    intentos: Mapped[int] = mapped_column(Integer, nullable=False, default=0, server_default="0")
    usado: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class AccessAudit(PrivateBase):
    __tablename__ = "auditoria_acceso"

    id: Mapped[int] = mapped_column(BigInteger().with_variant(Integer, "sqlite"), Identity(), primary_key=True)
    actor_id: Mapped[int | None] = mapped_column(BigInteger)
    usuario_id: Mapped[int] = mapped_column(BigInteger)
    accion: Mapped[str] = mapped_column(String, nullable=False)
    fecha: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class CustomerCode(PrivateBase):
    __tablename__ = "codigo_cliente"

    clave: Mapped[str] = mapped_column(String(64), primary_key=True)
    digest: Mapped[str] = mapped_column(String(64))
    vence: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    intentos: Mapped[int] = mapped_column(Integer, default=0)
    verificado: Mapped[bool] = mapped_column(default=False)
