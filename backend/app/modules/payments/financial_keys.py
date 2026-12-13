"""Una decisión por UUID, sin caducidad ni material de pago recuperable."""
from hashlib import sha256

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert

from app.core.config import settings
from app.modules.mobile.model import mp_keys as keys


def context(actor, profile):
    value = (f"{settings.app_env}:{profile.environment}:{profile.application_id}:"
             f"{profile.collector_id}:{actor.id}")
    return sha256(value.encode()).hexdigest()


def verify_context(actor, profile, supplied):
    from .profile_recovery import sandbox
    if sandbox(profile) and supplied is None:
        raise HTTPException(409, "Actualizar contexto financiero")
    if supplied is not None and supplied != context(actor, profile):
        raise HTTPException(409, "Contexto financiero incompatible")


def decide(db, actor, profile, key, oid, *, close=False, token=None):
    # NULL en pedido_id identifica exclusivamente un alta. No actualizar al competir.
    identity = dict(clave=str(key), usuario_id=actor.id, pedido_id=oid,
                    contexto=context(actor, profile), cerrada=close)
    digest = None
    if token is not None:
        scope = f"{profile.environment}:{profile.collector_id}:"
        digest = sha256((scope + token.get_secret_value()).encode()).hexdigest()
    statement = sqlite_insert if db.get_bind().dialect.name == "sqlite" else insert
    created = db.scalar(statement(keys).values(**identity, huella=digest)
                        .on_conflict_do_nothing().returning(keys.c.clave))
    if created is not None:
        return True
    # Segunda sentencia para ver al ganador tras esperar su commit en READ COMMITTED.
    existing = db.execute(select(keys).where(keys.c.clave == str(key))).mappings().first()
    if not existing or any(existing[k] != v for k, v in identity.items()):
        raise HTTPException(409, "Operación incompatible. Consultar la referencia original")
    return False
