from fastapi import HTTPException

from app.core.config import settings
from app.core.roles import RoleID



def check_employee_session(db, user):
    if user.rol_id == RoleID.EMPLEADO:
        from app.core.permissions import employee_branch_id

        employee_branch_id(db, user, lock=False)


def administrative_contract(message):
    if settings.administracion_habilitada:
        raise HTTPException(409, message)
