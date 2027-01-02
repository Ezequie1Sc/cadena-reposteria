"""Punto de entrada principal de la API."""

from pathlib import Path

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles

from app.core.errors import register_error_handlers
from app.core.config import settings


# ============================================================
# RUTAS GENERALES
# ============================================================

from app.api.routes.health import router as health_router
from app.api.routes.roles import router as roles_router
from app.api.routes.auth import router as auth_router


# ============================================================
# MÓDULOS DEL SISTEMA
# ============================================================

from app.modules.products.routes import router as products_router
from app.modules.categories.routes import router as categories_router
from app.modules.geocoding.routes import router as geocoding_router
from app.modules.branches.routes import router as branches_router
from app.modules.customers.routes import router as customers_router
from app.modules.staff.routes import router as staff_router
from app.modules.users.routes import router as users_router
from app.modules.inventory.routes import router as inventory_router
from app.modules.orders.routes import router as orders_router

import app.db.models as registered_models  # noqa: F401

from app.modules.sales.routes import router as sales_router
from app.modules.payments.routes import router as payments_router
from app.modules.payments.checkout_routes import router as checkout_router
from app.modules.payments.native_routes import router as native_router
from app.modules.payments.native_body import NativeBodyLimit
from app.modules.tickets.routes import router as tickets_router
from app.modules.invoices.routes import router as invoices_router
from app.modules.reports.routes import router as reports_router

from app.modules.orders.customer_routes import (
    router as orders_customer_routes,
)

from app.modules.customers.self_routes import (
    router as customers_self_routes,
)

from app.modules.branches.proximity_routes import (
    router as branches_proximity_routes,
)


# ============================================================
# CONFIGURACIÓN DE FASTAPI
# ============================================================

app = FastAPI(
    title=settings.app_name,
    description=(
        "API para administrar ventas, inventario, "
        "sucursales y pagos de una cadena de repostería."
    ),
    version="3.6.5",
    debug=settings.debug,
    docs_url="/docs"
    if settings.docs_enabled and settings.app_env not in {"production", "staging"}
    else None,
    redoc_url="/redoc"
    if settings.docs_enabled and settings.app_env not in {"production", "staging"}
    else None,
    openapi_url="/openapi.json"
    if settings.docs_enabled and settings.app_env not in {"production", "staging"}
    else None,
)


# ============================================================
# MANEJO DE ERRORES Y CORS
# ============================================================

register_error_handlers(app)
app.add_middleware(NativeBodyLimit)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins,
    allow_credentials=False,
    allow_methods=[
        "GET",
        "POST",
        "PUT",
        "PATCH",
        "DELETE",
        "OPTIONS",
    ],
    allow_headers=[
        "Authorization",
        "Content-Type",
        "Idempotency-Key",
        "X-Financial-Context",
    ],
)


# ============================================================
# RECURSOS ESTÁTICOS DE CORREOS
# ============================================================

EMAIL_ASSETS_DIRECTORY = Path(__file__).resolve().parent / "static" / "emails" / "png"

app.mount(
    "/static/emails/png",
    StaticFiles(
        directory=str(EMAIL_ASSETS_DIRECTORY),
        html=False,
        follow_symlink=False,
    ),
    name="email_assets",
)


# ============================================================
# REGISTRO DE RUTAS GENERALES
# ============================================================

app.include_router(health_router)
app.include_router(checkout_router)
app.include_router(native_router)
app.include_router(roles_router)
app.include_router(auth_router)


# ============================================================
# REGISTRO DE MÓDULOS
# ============================================================

from app.core.permissions import operational_permission

catalog_access = [operational_permission("vender", "operar_caja", "gestionar_pedidos")]
app.include_router(products_router, dependencies=catalog_access)
app.include_router(categories_router, dependencies=catalog_access)
app.include_router(geocoding_router)
app.include_router(branches_router, dependencies=catalog_access)
app.include_router(customers_router)
app.include_router(staff_router)
app.include_router(users_router)
app.include_router(inventory_router, dependencies=catalog_access)
app.include_router(
    orders_router, dependencies=[operational_permission("gestionar_pedidos")]
)
app.include_router(sales_router, dependencies=[operational_permission("vender")])
app.include_router(
    payments_router,
    dependencies=[operational_permission("vender", "gestionar_pedidos")],
)
app.include_router(
    tickets_router, dependencies=[operational_permission("vender", "gestionar_pedidos")]
)
app.include_router(invoices_router, dependencies=[operational_permission("vender")])
app.include_router(reports_router)
app.include_router(orders_customer_routes)
app.include_router(customers_self_routes)
app.include_router(branches_proximity_routes, dependencies=catalog_access)


# ============================================================
# ADMINISTRACIÓN INTERNA
# ============================================================

if settings.administracion_habilitada:
    from app.modules.administracion import (
        catalog,
        company,
        mp_oauth,
        images,
    )

    from app.modules.administracion.upload_limit import (
        UploadLimit,
    )

    app.add_middleware(UploadLimit)

    for administrative_router in (
        catalog.router,
        company.router,
        mp_oauth.router,
        images.router,
    ):
        app.include_router(administrative_router, dependencies=catalog_access)


# ============================================================
# ENDPOINT PRINCIPAL
# ============================================================


@app.get("/", tags=["Inicio"])
def root():
    """Comprueba que la API está disponible."""

    return {
        "message": "Sistema de Gestión de Repostería",
        "status": "ok",
    }


from app.modules.pos.routes import router as pos_router

app.include_router(
    pos_router, dependencies=[operational_permission("vender", "operar_caja")]
)

from app.modules.mobile.routes import router as mobile_router

app.include_router(mobile_router)
