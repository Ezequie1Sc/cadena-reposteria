from fastapi import HTTPException

from app.core.config import settings
from app.core.roles import RoleID


def check_employee_session(db, user):
    if user.rol_id == RoleID.EMPLEADO:
        from sqlalchemy import select
        from app.modules.branches.model import Branch
        from app.modules.employees.model import Employee
        from app.modules.pos.model import access

        row = db.execute(
            select(Employee, access)
            .join(Branch, Branch.id == Employee.sucursal_id)
            .outerjoin(access, access.c.usuario_id == Employee.usuario_id)
            .where(Employee.usuario_id == user.id, Employee.activo, Branch.activo)
        ).first()
        if not row or row.baja or row.suspendido:
            raise HTTPException(403, "Se requiere una asignación activa de sucursal")
        return row


def administrative_contract(message):
    if settings.administracion_habilitada:
        raise HTTPException(409, message)
