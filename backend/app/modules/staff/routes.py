"""Rutas administrativas de alta y gestión presencial de accesos."""

from typing import Annotated

from fastapi import APIRouter, HTTPException, Query, Response

from app.core.auth import DbSession
from app.core.admin_auth import RecentAdmin
from app.core.permissions import AdminUser
from app.core.roles import RoleID
from . import service
from .schemas import (
    Account,
    AccountList,
    Activation,
    AdminCreate,
    AdminPatch,
    EmployeeCreate,
    EmployeePatch,
    Recovery,
    State,
)


def management_router(prefix, role, create_schema, patch_schema):
    api = APIRouter(prefix=prefix, tags=[prefix[1:].capitalize()])

    @api.post("", status_code=201, response_model=Activation)
    def create(
        data: create_schema, db: DbSession, actor: RecentAdmin, response: Response
    ):
        response.headers["Cache-Control"] = "no-store"
        return service.create(db, actor, role, data)

    @api.get("", response_model=AccountList)
    def list_accounts(
        db: DbSession,
        actor: AdminUser,
        busqueda: Annotated[str | None, Query(max_length=100)] = None,
        estado: State | None = None,
        sucursal_id: Annotated[int | None, Query(gt=0)] = None,
        offset: Annotated[int, Query(ge=0)] = 0,
        limit: Annotated[int, Query(ge=1, le=100)] = 20,
    ):
        if role == RoleID.ADMINISTRADOR and sucursal_id is not None:
            raise HTTPException(422, "El filtro de sucursal corresponde a empleados")
        return service.list_accounts(
            db, role, busqueda, estado, sucursal_id, offset, limit
        )

    @api.get("/{id}", response_model=Account)
    def detail(id: int, db: DbSession, actor: AdminUser):
        return service.public_account(*service.get_account(db, role, id))

    @api.patch("/{id}", response_model=Account)
    def edit(id: int, data: patch_schema, db: DbSession, actor: RecentAdmin):
        return service.patch(db, actor, role, id, data)

    def action_endpoint(action):
        def execute(id: int, db: DbSession, actor: RecentAdmin, response: Response):
            response.headers["Cache-Control"] = "no-store"
            return service.change_access(db, actor, role, id, action)

        return execute

    for action, model in [
        ("suspender", Account),
        ("reactivar", Account),
        ("revocar-sesiones", Account),
        ("codigo-activacion", Activation),
        ("restablecer-acceso", Recovery),
    ] + ([("baja",Account)] if role==RoleID.EMPLEADO else []):
        api.add_api_route(
            "/{id}/" + action,
            action_endpoint(action),
            methods=["POST"],
            name=action,
            response_model=model,
        )
    return api


router = APIRouter()
router.include_router(
    management_router("/administradores", RoleID.ADMINISTRADOR, AdminCreate, AdminPatch)
)
router.include_router(
    management_router("/empleados", RoleID.EMPLEADO, EmployeeCreate, EmployeePatch)
)
