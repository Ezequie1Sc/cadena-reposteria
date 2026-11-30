"""La auditoría se confirma dentro de la misma transacción que el cambio de acceso."""

from sqlalchemy.orm import Session

from app.modules.auth.access_model import AccessAudit


def record_event(db: Session, actor_id: int | None, usuario_id: int, accion: str) -> None:
    db.add(AccessAudit(actor_id=actor_id, usuario_id=usuario_id, accion=accion))
