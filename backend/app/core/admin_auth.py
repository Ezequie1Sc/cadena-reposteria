"""Confirmación administrativa mediante un inicio de sesión reciente."""

from time import time
from typing import Annotated

from fastapi import Depends, HTTPException, Request

from app.core.permissions import AdminUser
from app.modules.users.model import User


def recent_admin(actor: AdminUser, request: Request):
    # En este sistema solamente un login con contraseña emite un JWT.
    if time() - request.state.authenticated_at > 300:
        raise HTTPException(403, "Vuelve a iniciar sesión para confirmar la operación")
    return actor


RecentAdmin = Annotated[User, Depends(recent_admin)]
