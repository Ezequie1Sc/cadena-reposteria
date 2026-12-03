import pytest
from tests.security.conftest import (
    security_db as security_db,
    security_client as security_client,
    headers as headers,
    test_hash as test_hash,
)
from app.modules.payments.model import PaymentMethod


@pytest.fixture(autouse=True)
def methods(security_db):
    for i, name in enumerate(["EFECTIVO", "SPEI", "DEPOSITO", "TARJETA"], 1):
        security_db.add(PaymentMethod(id=i, codigo=name, nombre=name, activo=True))
    security_db.commit()

@pytest.fixture
def legacy_seed_client(security_db, security_client, headers):
    """Ejecuta la creación de datos históricos fuera de la API instalada."""
    from fastapi import FastAPI
    from fastapi.testclient import TestClient
    from app.db.session import get_db
    from app.core.errors import register_error_handlers
    from app.core.auth import DbSession
    from app.core.permissions import StaffUser
    from app.modules.sales.schemas import SaleCreate,SaleResponse
    from app.modules.sales.service import create_sale
    from app.shared.commerce import Key
    app=FastAPI()
    register_error_handlers(app)
    @app.post("/fixture/reserva-v2",response_model=SaleResponse,status_code=201)
    def seed(data:SaleCreate,db:DbSession,actor:StaffUser,key:Key):
        return create_sale(db,actor,data,key)
    app.dependency_overrides[get_db]=lambda:security_db
    for branch,uid in [(1,2),(2,5)]:
        box=security_client.post("/pos/cajas",headers=headers(1),json={"sucursal_id":branch,"nombre":"Caja histórica"}).json()
        security_client.post("/pos/sesiones",headers=headers(uid),json={"caja_id":box["id"],"fondo":100}).raise_for_status()
    with TestClient(app,raise_server_exceptions=False) as seed_client:
        security_client.seed=seed_client
        yield seed_client

@pytest.fixture(autouse=True)
def historical_setup(request):
    if request.module.__name__.endswith(("test_access_and_validation","test_workflows","test_staff_branch_scope")):
        request.getfixturevalue("legacy_seed_client")
