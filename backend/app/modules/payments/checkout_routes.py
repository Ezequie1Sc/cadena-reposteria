from datetime import datetime, timezone
from decimal import Decimal
from typing import Annotated, Literal

from fastapi import APIRouter, Header, HTTPException, Query, Request, Security
from fastapi.security import APIKeyHeader
from sqlalchemy import select, update
from pydantic import AwareDatetime, Field, field_validator

from app.core.auth import DbSession
from app.core.permissions import AdminUser
from app.modules.auth.rate_limit_repository import rate_limit_repository
from app.modules.mobile.model import mp_attempt, mp_event
from app.modules.orders.customer_routes import ClientUser
from app.modules.orders.model import Order
from app.modules.sales.model import Sale
from app.shared.commerce import Key, Limit, Offset, PositiveID, StrictModel, own_customer, utcnow
from . import checkout, hmac_diagnostics, mercado_pago
from .model import Payment


class CheckoutResponse(StrictModel):
    pago_id: int
    estado: str
    estado_checkout: str
    estado_pedido: str
    estado_reserva: Literal["ACTIVA", "VENCIDA", "CERRADA", "APLICADA"]
    checkout_url: str | None = Field(description="URL oficial para abrir el checkout mientras el intento es pagable. Puede ser null al consultar un pago.")
    vence: datetime
    accion: Literal["ABRIR_CHECKOUT", "RECUPERAR_CHECKOUT", "CONSULTAR", "FINALIZAR",
                    "RESERVA_VENCIDA", "REVISION"]


class NotificationResult(StrictModel):
    recibido: bool


class FinancialEvent(StrictModel):
    pago_id: int | None
    pago_externo: str
    version: datetime
    estado: str
    resultado: str
    moneda: str
    monto: Decimal
    reembolsado: Decimal
    resolucion: str | None
    resuelto_por: int | None
    resuelto_at: datetime | None

    @field_validator("version", "resuelto_at")
    @classmethod
    def as_utc(cls, value):
        return value.replace(tzinfo=timezone.utc) if value and value.tzinfo is None else value


class Review(StrictModel):
    pago_externo: str = Field(pattern=r"^(?:[0-9]{1,32}|ORD[A-Z0-9]{1,61})$")
    version: AwareDatetime
    resolucion: str = Field(min_length=5, max_length=200)


router = APIRouter(tags=["Checkout Pro"], responses={
    401: {"description": "Autenticación inválida"}, 403: {"description": "Permiso insuficiente"},
    404: {"description": "Recurso no encontrado"}, 409: {"description": "Reserva o estado incompatible"},
    429: {"description": "Límite de solicitudes"}, 503: {"description": "Proveedor no disponible o pendiente de conciliación"},
})


class CheckoutRequest(StrictModel):
    pass


@router.post("/movil/pedidos/{oid}/checkout-pro", response_model=CheckoutResponse)
def start(oid: PositiveID, db: DbSession, actor: ClientUser, idempotency_key: Key,
          data: CheckoutRequest | None = None):
    checkout.enabled()
    limit = rate_limit_repository.record_attempt(db, key=f"checkout_mp:{actor.id}", limit=12, window_seconds=60)
    if not limit.allowed:
        raise HTTPException(429, "Demasiados intentos", headers={"Retry-After": str(limit.retry_after)})
    return checkout.start(db, actor, oid, idempotency_key)


@router.get("/movil/pedidos/{oid}/checkout-pro", response_model=CheckoutResponse)
def latest(oid: PositiveID, db: DbSession, actor: ClientUser, pago_id: PositiveID | None = None):
    stmt = (select(mp_attempt.c.pago_id).join(Payment, Payment.id == mp_attempt.c.pago_id)
            .join(Sale, Sale.id == Payment.venta_id).join(Order, Order.id == Sale.pedido_id)
            .where(Order.id == oid, Order.cliente_id == own_customer(db, actor).id,
                   mp_attempt.c.producto == "CHECKOUT_PRO"))
    if pago_id is not None:
        stmt = stmt.where(Payment.id == pago_id)
    pid = db.scalar(stmt.order_by(Payment.id.desc()).limit(1))
    if not pid:
        raise HTTPException(404, "Intento no encontrado")
    return checkout.overview(db, pid)


@router.get("/administracion/pagos/mercado-pago/eventos", response_model=list[FinancialEvent])
def events(db: DbSession, actor: AdminUser, limit: Limit = 50, offset: Offset = 0):
    return db.execute(select(mp_event).order_by(mp_event.c.version.desc(), mp_event.c.pago_externo)
                      .limit(limit).offset(offset)).mappings().all()


class SignatureHeader(APIKeyHeader):
    async def __call__(self, request: Request):
        if not request.headers.get(self.model.name):
            # Rechazo previo al validador: se registra antes de delegar la respuesta original.
            profile = "CHECKOUT_API" if request.url.path.endswith("/checkout-api") else "CHECKOUT_PRO"
            mercado_pago.log_hmac("signature_missing", profile)
        return await super().__call__(request)


signature_header = SignatureHeader(name="x-signature", scheme_name="MercadoPagoHMAC",
                               description="HMAC-SHA256 del manifiesto de Mercado Pago")


@router.post("/webhooks/mercado-pago", response_model=NotificationResult)
def webhook(db: DbSession, resource: Annotated[str, Query(alias="data.id", max_length=64)],
            x_signature: Annotated[str, Security(signature_header)],
            x_request_id: Annotated[str, Header(max_length=160)],
            request: Request = None):
    from app.core.config import settings
    from app.core.payment_profiles import PaymentProfileRegistry
    profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_PRO", for_creation=False)
    mercado_pago.verify_signature(
        resource, x_request_id, x_signature, secret=profile.webhook_secret.get_secret_value(),
        log_profile="CHECKOUT_PRO", diagnose=hmac_diagnostics.build(request, profile, "CHECKOUT_PRO"),
    )
    path = "/v1/orders/" if resource.startswith("ORD") else "/v1/payments/"
    data = mercado_pago.request("GET", path + resource, profile=profile)
    checkout.apply_payment(db, resource, data, expected_product="CHECKOUT_PRO", profile=profile)
    return {"recibido": True}


@router.put("/administracion/pagos/mercado-pago/resolucion", response_model=FinancialEvent)
def resolve(data: Review, db: DbSession, actor: AdminUser):
    where = (mp_event.c.pago_externo == data.pago_externo, mp_event.c.version == data.version)
    row = db.execute(select(mp_event).where(*where).with_for_update()).mappings().first()
    if not row:
        raise HTTPException(404, "Evento no encontrado")
    if row["resolucion"] == data.resolucion and row["resuelto_por"] == actor.id:
        return row
    if row["resuelto_por"] or row["resultado"] in {"APLICADO","EVENTO_ANTERIOR"}:
        raise HTTPException(409, "Evento sin revisión pendiente")
    result = db.execute(update(mp_event).where(*where).values(
        resolucion=data.resolucion, resuelto_por=actor.id, resuelto_at=utcnow()
    ).returning(*mp_event.c)).mappings().one()
    db.commit()
    return result
