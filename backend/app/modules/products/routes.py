from app.core.roles import RoleID
from app.core.auth import CurrentUser
from app.modules.administracion.access import administrative_contract
from app.core.permissions import AdminUser

import logging
from typing import Annotated

from fastapi import (
    APIRouter,
    Depends,
    HTTPException,
    Path,
    Query,
    Response,
    status,
)
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.modules.products.schemas import (
    ProductCreate,
    ProductListResponse,
    ProductResponse,
    ProductUpdate,
)
from app.modules.products.service import product_service
from app.modules.products.repository import product_repository


logger = logging.getLogger(__name__)

router = APIRouter(
    prefix="/productos",
    tags=["Productos"],
)

DbSession = Annotated[Session, Depends(get_db)]


@router.get(
    "",
    response_model=ProductListResponse,
    summary="Listar productos",
)
def get_products(
    actor: CurrentUser,
    db: DbSession,
    busqueda: str | None = Query(
        default=None,
        min_length=1,
        max_length=100,
    ),
    categoria_id: int | None = Query(
        default=None,
        ge=1,
    ),
    solo_activos: bool = Query(
        default=True,
        description="Mostrar únicamente productos activos",
    ),
    limit: Annotated[int, Query(ge=1, le=100)] = 100,
    offset: Annotated[int, Query(ge=0)] = 0,
):
    if actor.rol_id != RoleID.ADMINISTRADOR and not solo_activos:
        raise HTTPException(
            status_code=403, detail="Solo administración puede consultar inactivos"
        )

    try:
        options = {}
        if actor.rol_id == RoleID.EMPLEADO:
            from app.core.permissions import employee_branch_id

            options["sucursal_id"] = employee_branch_id(db, actor)
        products = product_service.get_products(
            **options,
            limit=limit,
            offset=offset,
            db=db,
            busqueda=busqueda,
            categoria_id=categoria_id,
            solo_activos=solo_activos,
        )

        return ProductListResponse(
            total=len(products)
            if not offset and len(products) < limit
            else product_repository.count(
                db,
                busqueda=busqueda,
                categoria_id=categoria_id,
                solo_activos=solo_activos,
                **options,
            ),
            productos=products,
        )

    except SQLAlchemyError:
        logger.exception("Error al listar productos")
        raise HTTPException(
            status_code=503,
            detail="No fue posible consultar los productos",
        ) from None


@router.get(
    "/{product_id}",
    response_model=ProductResponse,
    responses={404: {"description": "Producto no encontrado"}},
    summary="Consultar producto",
)
def get_product(
    actor: CurrentUser,
    db: DbSession,
    product_id: int = Path(gt=0),
):
    try:
        if actor.rol_id == RoleID.EMPLEADO:
            from app.core.permissions import employee_branch_id
            from app.modules.inventory.model import Inventory
            from sqlalchemy import select

            if not db.scalar(
                select(Inventory.id).where(
                    Inventory.producto_id == product_id,
                    Inventory.sucursal_id == employee_branch_id(db, actor),
                    Inventory.asignado,
                )
            ):
                raise HTTPException(404, "Producto no encontrado")
        product = product_service.get_product_by_id(
            db=db,
            product_id=product_id,
        )

        if product is None or (
            actor.rol_id != RoleID.ADMINISTRADOR and not product.activo
        ):
            raise HTTPException(
                status_code=404,
                detail="Producto no encontrado",
            )

        return product

    except SQLAlchemyError:
        logger.exception("Error al consultar producto %s", product_id)
        raise HTTPException(
            status_code=503,
            detail="No fue posible consultar el producto",
        ) from None


@router.post(
    "",
    response_model=ProductResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Crear producto (modo básico)",
    deprecated=True,
    responses={
        409: {
            "description": "Con administración habilitada, usa POST /administracion/productos"
        }
    },
)
def create_product(
    actor: AdminUser,
    data: ProductCreate,
    db: DbSession,
):
    try:
        administrative_contract("Utiliza /administracion/productos")
        return product_service.create_product(db, data)

    except SQLAlchemyError:
        db.rollback()
        logger.exception("Error al crear producto")
        raise HTTPException(
            status_code=503,
            detail="No fue posible crear el producto",
        ) from None


@router.patch(
    "/{product_id}",
    response_model=ProductResponse,
    summary="Actualizar producto",
)
def update_product(
    actor: AdminUser,
    data: ProductUpdate,
    db: DbSession,
    product_id: int = Path(gt=0),
):
    try:
        if data.model_fields_set & {"sku", "imagen_url"}:
            administrative_contract(
                "El SKU es inmutable y las fotos tienen una ruta propia"
            )
        return product_service.update_product(
            db=db,
            product_id=product_id,
            data=data,
        )

    except SQLAlchemyError:
        db.rollback()
        logger.exception("Error al actualizar producto %s", product_id)
        raise HTTPException(
            status_code=503,
            detail="No fue posible actualizar el producto",
        ) from None


@router.delete(
    "/{product_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Desactivar producto",
    description="Desactiva un producto sin eliminarlo físicamente.",
)
def deactivate_product(
    actor: AdminUser,
    db: DbSession,
    product_id: int = Path(gt=0),
):
    try:
        product_service.deactivate_product(db, product_id)
        return Response(status_code=status.HTTP_204_NO_CONTENT)

    except SQLAlchemyError:
        db.rollback()
        logger.exception("Error al desactivar producto %s", product_id)
        raise HTTPException(
            status_code=503,
            detail="No fue posible desactivar el producto",
        ) from None


@router.patch(
    "/{product_id}/reactivar",
    response_model=ProductResponse,
    summary="Reactivar producto",
)
def reactivate_product(
    actor: AdminUser,
    db: DbSession,
    product_id: int = Path(gt=0),
):
    try:
        return product_service.reactivate_product(
            db=db,
            product_id=product_id,
        )

    except SQLAlchemyError:
        db.rollback()
        logger.exception("Error al reactivar producto %s", product_id)
        raise HTTPException(
            status_code=503,
            detail="No fue posible reactivar el producto",
        ) from None
