"""Capacidades efectivas de la aplicación móvil para el cliente autenticado."""
from typing import Annotated, Literal
from uuid import UUID, uuid4
import re

from fastapi import Response, APIRouter, Depends, Header, HTTPException, Query, Request, Security
from pydantic import Field, SecretStr, field_validator
from sqlalchemy import select, update
from sqlalchemy import text

from app.core.auth import DbSession
from app.core.config import settings
from app.core import sandbox_identity
from app.core.payment_profiles import PaymentProfileRegistry
from app.modules.orders.customer_routes import ClientUser
from app.shared.commerce import PositiveID, StrictModel, atomic, own_customer
from app.shared.commerce_models import IdempotencyRecord
from app.modules.mobile.model import mp_attempt
from app.modules.mobile.operations import info, load
from app.modules.payments.model import Payment
from app.modules.sales.model import Sale
from app.modules.orders.model import Order
from app.modules.auth.rate_limit_repository import rate_limit_repository
from . import financial_keys, checkout, hmac_diagnostics, mercado_pago, mp_orders, profile_recovery, three_ds
from .checkout_routes import NotificationResult, signature_header


class PaymentCapabilities(StrictModel):
    checkout_pro: bool
    pagos_nativos: bool
    tarjetas_guardadas: bool
    marcas: list[str]
    autenticacion_adicional: Literal["NO_DISPONIBLE", "3DS_2_0"]
    public_key: str | None


class FinancialError(StrictModel):
    detail: str


router = APIRouter(tags=["Pagos móviles"], responses={
    401: {"description":"Se requiere autenticación", "model":FinancialError},
    403: {"description":"Permiso insuficiente", "model":FinancialError},
    404: {"description":"Recurso inaccesible", "model":FinancialError},
    409: {"description":"Operación incompatible o pendiente de conciliación"},
    422: {"description":"Solicitud financiera inválida", "model":FinancialError},
    429: {"description":"Demasiados intentos", "model":FinancialError},
    503: {"description":"Capacidad deshabilitada o resultado incierto", "model":FinancialError},
})


def wallet_enabled(actor: ClientUser):
    if not settings.saved_cards_available_for(getattr(actor, "id", None)):
        raise HTTPException(503, "Cartera digital pendiente de habilitación")


def native_enabled(actor: ClientUser):
    if not settings.native_payments_available_for(getattr(actor, "id", None)):
        raise HTTPException(503, "Pagos nativos pendientes de habilitación")


@router.post("/webhooks/mercado-pago/checkout-api", response_model=NotificationResult)
def native_notification(db: DbSession, resource: Annotated[str, Query(alias="data.id", pattern=r"^ORD[A-Z0-9]{1,61}$")],
                        signature: Annotated[str, Security(signature_header)],
                        request_id: Annotated[str, Header(alias="x-request-id", max_length=160)],
                        request: Request = None):
    # La conciliación debe seguir disponible para intentos existentes aunque se suspendan las altas.
    profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_API", for_creation=False)
    mercado_pago.verify_signature(
        resource, request_id, signature, secret=profile.webhook_secret.get_secret_value(),
        log_profile="CHECKOUT_API", diagnose=hmac_diagnostics.build(request, profile, "CHECKOUT_API"),
    )
    data = mercado_pago.request("GET", "/v1/orders/" + resource, profile=profile)
    snapshot = mp_orders.parse(data)
    if not snapshot.native_merchant_matches(profile) or snapshot.id != resource:
        raise HTTPException(409, "Order incompatible")
    checkout.apply_payment(db, resource, data, expected_product="CHECKOUT_API", profile=profile)
    return NotificationResult(recibido=True)


class TokenInput(StrictModel):
    token: SecretStr = Field(min_length=16, max_length=256)

    @field_validator("token")
    @classmethod
    def opaque_token(cls, value):
        raw = value.get_secret_value()
        if not raw.isascii() or not raw.isalnum() or raw.isdigit():
            raise ValueError("Token inválido")
        return value


class CardPayment(TokenInput):
    marca: str = Field(pattern=r"^[a-z][a-z0-9_]{1,31}$")
    tipo: Literal["credit_card", "debit_card"]
    tarjeta_id: UUID | None = None


class CardEnrollment(TokenInput):
    consentimiento: Literal[True]

    @field_validator("consentimiento", mode="before")
    @classmethod
    def explicit_consent(cls, value):
        if value is not True:
            raise ValueError("Se requiere consentimiento explícito")
        return value


class NativePayment(StrictModel):
    pago_id: int
    estado: str
    estado_pedido: str
    estado_reserva: str
    accion: Literal["CONSULTAR", "FINALIZAR", "REVISION"]
    moneda: Literal["MXN"]
    importe: str
    puede_reintentar: bool
    registro_tarjeta: Literal["OPERACION_INDEPENDIENTE"] = "OPERACION_INDEPENDIENTE"


class RecoveredPayment(NativePayment):
    estado_intento: str
    operacion_incierta: bool


def native_status(db, pid, *, actor, recovery=False):
    overview = checkout.overview(db, pid)
    payment = db.get(Payment, pid)
    action = overview["accion"]
    if overview["estado_checkout"] in {"CHALLENGE_PENDIENTE", "CREANDO"}:
        action = "REVISION"
    retry = (action == "FINALIZAR" and payment.estado in {"RECHAZADO","CANCELADO"}
             and overview["estado_reserva"] == "ACTIVA" and overview["estado_pedido"] == "PENDIENTE")
    if retry:
        try:
            native_enabled(actor)
            profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_API", for_creation=True)
            sale = db.get(Sale, payment.venta_id)
            order = db.get(Order, sale.pedido_id)
            checkout.payable(db, order, sale, info(db, order.id))
            checkout.check_native_history(db, sale, profile)
        except HTTPException:
            retry = False
    result = NativePayment(
        pago_id=pid, estado=payment.estado, estado_pedido=overview["estado_pedido"],
        estado_reserva=overview["estado_reserva"], moneda=payment.moneda,
        importe=format(payment.monto, ".2f"),
        puede_reintentar=retry,
        accion=action if action in {"FINALIZAR", "REVISION"} else "CONSULTAR",
    )
    if recovery:
        state = overview["estado_checkout"]
        return RecoveredPayment(**result.model_dump(), estado_intento=state,
                                operacion_incierta=state in {"CREANDO", "CONCILIACION"}
                                or (action == "REVISION" and payment.estado in {"PENDIENTE", "EN_PROCESO"}
                                    and state != "CHALLENGE_PENDIENTE"))
    return result


@router.get("/movil/pedidos/{oid}/pagos-nativos/recuperacion", response_model=RecoveredPayment)
def recover_payment(oid: PositiveID, db: DbSession, actor: ClientUser,
                    key: Annotated[UUID, Header(alias="Idempotency-Key")]):
    pid = db.scalar(select(IdempotencyRecord.recurso_id).where(
        IdempotencyRecord.usuario_id == actor.id, IdempotencyRecord.operacion == "checkout_api",
        IdempotencyRecord.clave == str(key)))
    if pid is None:
        sale_id = db.scalar(select(Sale.id).join(Order, Order.id == Sale.pedido_id).where(
            Order.id == oid, Order.cliente_id == own_customer(db, actor).id))
        if sale_id is not None and (checkout.needs_review(db, sale_id) or db.scalar(
            select(Payment.id).where(Payment.venta_id == sale_id,
                Payment.estado.in_(["PENDIENTE", "EN_PROCESO", "APROBADO"])).limit(1)
        ) is not None):
            raise HTTPException(409, "El pedido tiene otra operación financiera")
        raise HTTPException(404, "Intento no encontrado")
    require_owned_attempt(db, actor, oid, pid)
    quota = rate_limit_repository.record_attempt(db, key=f"reconcile_mp:{actor.id}", limit=6, window_seconds=60)
    if quota.allowed:
        reconcile_uncertain(db, pid)
    return native_status(db, pid, actor=actor, recovery=True)


def reconcile_uncertain(db, pid):
    """Resuelve un intento en CONCILIACION consultando la operación original.

    Solo lecturas en Mercado Pago (GET /v1/orders por la referencia persistida y
    GET /v1/orders/{id}) con el perfil financiero del intento. Se aplica el estado
    únicamente si aparece exactamente una orden cuya referencia, comercio,
    aplicación e importe coinciden; en cualquier otro caso el intento sigue en
    CONCILIACION. Nunca reenvía el pago ni cierra por ausencia de resultados.
    """
    row = checkout.attempt(db, pid)
    if row["producto"] != "CHECKOUT_API" or row["estado"] != "CONCILIACION":
        return
    try:
        checkout.reconcile_attempt(db, pid)
    except HTTPException as exc:
        db.rollback()
        if exc.status_code != 503:
            raise


@router.get("/movil/pedidos/{oid}/pagos-nativos/{pid}", response_model=NativePayment)
def read_payment(oid: PositiveID, pid: PositiveID, db: DbSession, actor: ClientUser):
    require_owned_attempt(db, actor, oid, pid)
    return native_status(db, pid, actor=actor)


def require_owned_attempt(db, actor, oid, pid):
    found = db.scalar(select(mp_attempt.c.pago_id).join(Payment, Payment.id == mp_attempt.c.pago_id)
        .join(Sale, Sale.id == Payment.venta_id).join(Order, Order.id == Sale.pedido_id)
        .where(Order.id == oid, Order.cliente_id == own_customer(db, actor).id,
               mp_attempt.c.producto == "CHECKOUT_API", Payment.id == pid))
    if found is None:
        raise HTTPException(404, "Intento no encontrado")
    context = (checkout.attempt(db, pid)["solicitud_orden"] or {}).get("contexto")
    if context is None:
        raise HTTPException(409, "Contexto histórico pendiente de revisión")
    profile, _ = PaymentProfileRegistry.diagnose(settings, "CHECKOUT_API")
    if profile is None:
        raise HTTPException(409, "Contexto financiero pendiente de revisión")
    if not profile_recovery.compatible(db, checkout.attempt(db, pid), profile):
        raise HTTPException(404, "Intento no encontrado")


@router.post("/movil/pedidos/{oid}/pagos-nativos/{pid}/3ds", response_class=Response, response_model=None,
             dependencies=[Depends(native_enabled)], responses={
                 200: {"description": "Iframe efímero",
                       "content": {"text/html": {"schema": {"type": "string"}}}, "headers": {
                     "Cache-Control": {"schema": {"type": "string"}},
                     "Content-Security-Policy": {"schema": {"type": "string"}},
                     "Referrer-Policy": {"schema": {"type": "string"}},
                     "X-Content-Type-Options": {"schema": {"type": "string"}},
                     "X-3DS-Expires-At": {"schema": {"type": "string", "format": "date-time"}}}},
                 204: {"description": "Consultar el pago actualizado"},
                 409: {"description": "Desafío, contexto, concurrencia o reserva incompatible",
                       "model": FinancialError},
                 500: {"description": "Error interno", "model": FinancialError},
                 503: {"description": "Autenticación no habilitada o no verificable", "model": FinancialError}})
def authenticate_payment(oid: PositiveID, pid: PositiveID, db: DbSession, actor: ClientUser,
                         key: Annotated[UUID, Header(alias="Idempotency-Key")]):
    """Consulta la Order original. Nunca recibe un resultado del cliente."""
    if not three_ds.MOBILE_VALIDATED:
        raise HTTPException(503, "Autenticación adicional deshabilitada")
    require_owned_attempt(db, actor, oid, pid)
    if not db.scalar(select(IdempotencyRecord.id).where(
            IdempotencyRecord.usuario_id == actor.id, IdempotencyRecord.operacion == "checkout_api",
            IdempotencyRecord.clave == str(key), IdempotencyRecord.recurso_id == pid)):
        raise HTTPException(404, "Intento no encontrado")
    quota = rate_limit_repository.record_attempt(db, key=f"challenge:{actor.id}", limit=12, window_seconds=60)
    if not quota.allowed:
        raise HTTPException(429, "Demasiadas consultas")
    row = checkout.attempt(db, pid)
    if row["estado"] != "CHALLENGE_PENDIENTE" or not row["orden_externa"]:
        raise HTTPException(409, "Consultar estado actual")
    profile = checkout.attempt_profile(db, row)
    created = db.get(Payment, pid).created_at
    db.commit()
    remote, data = mp_orders.obtain(row, first_send=False, created_at=created, profile=profile)
    if remote.status_detail == "pending_challenge" and remote.status != "action_required":
        raise HTTPException(409, "Estado de desafío incompatible")
    checkout.apply_payment(db, remote.id, data, expected_product="CHECKOUT_API", profile=profile)
    order, sale, mobile = load(db, oid)
    require_owned_attempt(db, actor, oid, pid)
    current = checkout.attempt(db, pid)
    pay = db.get(Payment, pid, populate_existing=True)
    if current["estado"] != "CHALLENGE_PENDIENTE":
        return Response(status_code=204, headers={"Cache-Control": "no-store"})
    if (pay.venta_id != sale.id or pay.estado != "PENDIENTE" or order.estado != "PENDIENTE"
            or sale.estado != "PENDIENTE" or mobile["fase"] != "RECIBIDO"
            or current["orden_externa"] != remote.id or checkout.needs_review(db, sale.id)
            or current["actualizado"] != remote.last_updated_date):
        raise HTTPException(409, "Consultar estado actual")
    return three_ds.challenge(data, created=created, sale_due=sale.vence_at,
                              payment_due=pay.fecha_vencimiento, transaction_id=pay.proveedor_payment_id,
                              amount=pay.monto)


@router.post("/movil/pedidos/{oid}/pagos-nativos", response_model=NativePayment,
             responses={413:{"model":FinancialError},415:{"model":FinancialError}},
             dependencies=[Depends(native_enabled)])
def pay(oid: PositiveID, data: CardPayment, db: DbSession, actor: ClientUser,
        key: Annotated[UUID, Header(alias="Idempotency-Key")],
        context: Annotated[str | None, Header(alias="X-Financial-Context", pattern="^[a-f0-9]{64}$")] = None):
    profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_API", for_creation=True)
    financial_keys.verify_context(actor, profile, context)
    limit = rate_limit_repository.record_attempt(db, key=f"checkout_api:{actor.id}", limit=12, window_seconds=60)
    if not limit.allowed:
        raise HTTPException(429, "Demasiados intentos", headers={"Retry-After": str(limit.retry_after)})
    fingerprint = {"marca": data.marca, "tipo": data.tipo,
                   "tarjeta": str(data.tarjeta_id) if data.tarjeta_id else None}
    prior = db.scalar(select(IdempotencyRecord.recurso_id).where(
        IdempotencyRecord.usuario_id == actor.id, IdempotencyRecord.operacion == "checkout_api",
        IdempotencyRecord.clave == str(key)))
    if prior is not None:
        pid, _ = checkout.reserve(db, actor, oid, str(key), native_intent=fingerprint, profile=profile, token=data.token)
        return native_status(db, pid, actor=actor)
    if not actor.email:
        raise HTTPException(409, "Se requiere correo del cliente")
    payer = {"email": actor.email}
    if data.tarjeta_id is not None:
        wallet_enabled(actor)
        wallet = wallet_for(db, actor, profile=profile, lock=True)
        card = db.execute(text("""SELECT c.cliente_externo,t.tarjeta_externa FROM gestion_interna.tarjetas_mp t
            JOIN gestion_interna.carteras_mp c ON c.id=t.cartera_id
            WHERE t.id=:card AND c.id=:wallet AND t.estado='ACTIVA' AND t.marca=:marca
            AND (t.anio,t.mes)>=(extract(year FROM current_date),extract(month FROM current_date))"""),
            {"wallet": wallet, "card": data.tarjeta_id, "marca": data.marca}).mappings().first()
        if not card:
            raise HTTPException(404, "Tarjeta activa no encontrada")
        customer = external_id(card.cliente_externo)
        reference = external_id(card.tarjeta_externa)
        remote = mercado_pago.request("GET", f"/v1/customers/{customer}/cards/{reference}", profile=profile)
        verify_card_owner(remote, reference, customer, profile=profile)
        if not isinstance(remote.get("payment_method"),dict) or remote["payment_method"].get("id") != data.marca:
            raise HTTPException(409, "Método de tarjeta sin confirmar")
        payer["customer_id"] = customer
    pid, first = checkout.reserve(db, actor, oid, str(key), native_intent=fingerprint, profile=profile, token=data.token)
    if first:
        row = checkout.attempt(db, pid)
        total = row["solicitud_orden"]["total_amount"]
        db.commit()
        order_request = {"type": "online", "processing_mode": "automatic", "external_reference": row["referencia"],
                         "total_amount": total, "payer": payer, "transactions": {"payments": [{"amount": total,
                         "payment_method": {"id": data.marca, "type": data.tipo,
                         "token": data.token.get_secret_value(), "installments": 1}}]}}
        # Request 3DS only when the app can present the challenge (capabilities report 3DS_2_0).
        # Otherwise Mercado Pago could demand a challenge nobody can complete and the payment
        # would sit in CHALLENGE_PENDIENTE until it expires. Omitting the node uses the official
        # default validation "never"; liability_shift must not be sent with it.
        if three_ds.MOBILE_VALIDATED:
            order_request["config"] = {"online": {"transaction_security": {
                "validation": "on_fraud_risk", "liability_shift": "required"}}}
        try:
            response = mercado_pago.request("POST", "/v1/orders", idempotency_key=row["clave_orden"], profile=profile,
                json=order_request)
            order = mp_orders.parse(response)
            if order.external_reference != row["referencia"] or not order.native_merchant_matches(profile):
                raise HTTPException(503, "Identidad externa sin confirmar")
            checkout.apply_payment(db, order.id, response, profile=profile)
        except HTTPException:
            db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == pid,
                       mp_attempt.c.actualizado.is_(None)).values(estado="CONCILIACION"))
            db.commit()
            # Un pago rechazado dentro de POST /v1/orders llega como error HTTP pero la
            # orden existe: se localiza por su referencia en lugar de dejarlo incierto.
            reconcile_uncertain(db, pid)
    return native_status(db, pid, actor=actor)


class SavedCard(StrictModel):
    id: UUID
    tarjeta_sdk: str
    marca: str
    ultimos_cuatro: str
    mes: int
    anio: int
    predeterminada: bool
    estado: Literal["ACTIVA", "ELIMINACION_INCIERTA"]


class EnrollmentRecovery(StrictModel):
    accion: Literal["FINALIZAR", "REVISION"]
    estado: Literal["CONFIRMADA", "ELIMINADA", "INCIERTA", "SIN_ENVIO_TARJETA"]
    tarjeta: SavedCard | None


@router.get("/movil/cartera/tarjetas/recuperacion", response_model=EnrollmentRecovery)
def recover_enrollment(db: DbSession, actor: ClientUser,
                       key: Annotated[UUID, Header(alias="Idempotency-Key")]):
    profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_API", for_creation=False)
    if profile_recovery.enrollment_not_sent(db, actor, key, profile):
        return EnrollmentRecovery(accion="FINALIZAR", estado="SIN_ENVIO_TARJETA", tarjeta=None)
    wallet = wallet_for(db, actor, profile=profile)
    if wallet is None and db.scalar(text("""SELECT id FROM gestion_interna.carteras_mp
        WHERE cliente_id=:cid AND comercio=:comercio AND ambiente=:ambiente
        AND aplicacion=:aplicacion AND estado='CREANDO'"""),
        {"cid": own_customer(db, actor).id, **profile.financial_context}):
        raise HTTPException(409, "Asociación de cartera pendiente de conciliación")
    row = db.execute(text("""SELECT t.id,t.tarjeta_externa AS tarjeta_sdk,t.marca,t.ultimos_cuatro,
        t.mes,t.anio,t.predeterminada,t.estado FROM gestion_interna.altas_tarjeta_mp a
        LEFT JOIN gestion_interna.tarjetas_mp t ON t.id=a.tarjeta_id AND t.cartera_id=a.cartera_id
        WHERE a.cartera_id=:wallet AND a.clave=:key"""),
        {"wallet": wallet, "key": key}).mappings().first()
    if row is None:
        raise HTTPException(404, "Alta no encontrada")
    if row.estado == "ACTIVA":
        return EnrollmentRecovery(accion="FINALIZAR", estado="CONFIRMADA", tarjeta=SavedCard(**row))
    if row.estado == "ELIMINADA":
        return EnrollmentRecovery(accion="FINALIZAR", estado="ELIMINADA", tarjeta=None)
    return EnrollmentRecovery(accion="REVISION", estado="INCIERTA", tarjeta=None)


def wallet_for(db, actor, *, profile, lock=False):
    """Resuelve la cartera del usuario validando procedencia estricta de aplicación nativa."""
    suffix = " FOR UPDATE" if lock else ""
    row = db.execute(text("""SELECT id, estado, aplicacion FROM gestion_interna.carteras_mp
        WHERE cliente_id=:cid AND comercio=:comercio AND ambiente=:ambiente""" + suffix), {
        "cid": own_customer(db, actor).id,
        "comercio": profile.collector_id,
        "ambiente": profile.environment,
    }).mappings().first()
    if row is None:
        return None
    if row.aplicacion is None or row.aplicacion != profile.application_id:
        raise HTTPException(409, "Cartera histórica de aplicación incompatible pendiente de revisión")
    if row.estado != "ACTIVA":
        return None
    return row.id


def external_id(value):
    if type(value) not in (int, str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,128}", str(value)):
        raise HTTPException(503, "Referencia externa sin confirmar")
    return str(value)


def verify_card_owner(data, card, customer, *, profile):
    if (external_id(data.get("id")) != card or external_id(data.get("customer_id")) != customer
            or external_id(data.get("user_id")) != str(profile.collector_id)
            or data.get("live_mode") is not (profile.environment == "production")):
        raise HTTPException(503, "Identidad de tarjeta sin confirmar")


def confirmed_cards(customer, *, profile):
    result = mercado_pago.request("GET", f"/v1/customers/{customer}/cards", expected_type=list, profile=profile)
    confirmed = set()
    for remote in result:
        if not isinstance(remote, dict):
            raise HTTPException(503, "Listado de tarjetas sin confirmar")
        reference = external_id(remote.get("id"))
        verify_card_owner(remote, reference, customer, profile=profile)
        confirmed.add(reference)
    return confirmed


def ensure_wallet(db, actor, *, profile):
    existing = wallet_for(db, actor, profile=profile)
    if existing:
        return existing
    cid = own_customer(db, actor).id
    email = actor.email
    if not email:
        raise HTTPException(409, "Se requiere correo del cliente")
    wallet = db.scalar(text("""INSERT INTO gestion_interna.carteras_mp(cliente_id, comercio, ambiente, aplicacion, estado)
        VALUES (:cid,:seller,:env,:app,'CREANDO') ON CONFLICT DO NOTHING RETURNING id"""),
        {"cid": cid, "seller": profile.collector_id,
         "env": profile.environment, "app": profile.application_id})
    if wallet is None and profile_recovery.sandbox(profile):
        wid = db.scalar(text("""SELECT id FROM gestion_interna.carteras_mp WHERE cliente_id=:cid
            AND comercio=:comercio AND ambiente=:ambiente AND aplicacion=:aplicacion
            AND estado='INCIERTA' FOR UPDATE"""), dict(cid=cid, **profile.financial_context))
        if wid:
            wallet = profile_recovery.claim_restart(db, wid, cid, profile)
    db.commit()
    if wallet is None:
        raise HTTPException(409, "Asociación de cliente pendiente de conciliación")
    # Únicamente la respuesta directa de la creación permite asociar esta identidad.
    remote = mercado_pago.request("POST", "/v1/customers", json={"email": email}, profile=profile)
    customer = external_id(remote.get("id"))
    if remote.get("email") != email:
        raise HTTPException(503, "Asociación de cliente pendiente de conciliación")
    activated = db.execute(text("""UPDATE gestion_interna.carteras_mp SET estado='ACTIVA',cliente_externo=:customer
        WHERE id=:wallet AND estado='CREANDO' AND aplicacion=:app"""),
        {"wallet": wallet, "customer": customer, "app": profile.application_id})
    if activated.rowcount != 1:
        db.rollback()
        raise HTTPException(409, "Creación de cartera superada")
    db.commit()
    return wallet


@router.post("/movil/cartera/tarjetas", response_model=SavedCard, dependencies=[Depends(wallet_enabled)],
             responses={413:{"model":FinancialError},415:{"model":FinancialError}})
def enroll(data: CardEnrollment, db: DbSession, actor: ClientUser,
           key: Annotated[UUID, Header(alias="Idempotency-Key")],
           context: Annotated[str | None, Header(alias="X-Financial-Context", pattern="^[a-f0-9]{64}$")] = None):
    profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_API", for_creation=False)
    financial_keys.verify_context(actor, profile, context)
    quota = rate_limit_repository.record_attempt(db, key=f"wallet_enroll:{actor.id}", limit=12, window_seconds=60)
    if not quota.allowed:
        raise HTTPException(429, "Demasiados intentos", headers={"Retry-After": str(quota.retry_after)})
    cid = own_customer(db, actor).id
    fresh = financial_keys.decide(db, actor, profile, key, None, token=data.token)
    if fresh and db.scalar(text("""SELECT 1 FROM gestion_interna.altas_tarjeta_mp a
            JOIN gestion_interna.carteras_mp c ON c.id=a.cartera_id
            WHERE a.clave=:key AND (c.cliente_id<>:cid OR c.comercio<>:comercio
                OR c.ambiente<>:ambiente OR c.aplicacion IS DISTINCT FROM :aplicacion) LIMIT 1"""),
            {"key": key, "cid": cid, **profile.financial_context}):
        raise HTTPException(409, "Alta en otro contexto")
    if not fresh and not db.scalar(text("""SELECT 1 FROM gestion_interna.altas_tarjeta_mp
            WHERE clave=:key AND cartera_id=:wallet"""),
            {"key": key, "wallet": wallet_for(db, actor, profile=profile)}):
        raise HTTPException(409, "Alta sin correspondencia verificable")
    wallet = ensure_wallet(db, actor, profile=profile)
    params = {"wallet": wallet, "key": key}
    customer = db.scalar(text("""SELECT cliente_externo FROM gestion_interna.carteras_mp
        WHERE id=:wallet FOR UPDATE"""), params)
    prior = db.execute(text("""SELECT t.id,tarjeta_externa AS tarjeta_sdk,marca,ultimos_cuatro,mes,anio,predeterminada,estado
        FROM gestion_interna.altas_tarjeta_mp a JOIN gestion_interna.tarjetas_mp t ON t.id=a.tarjeta_id
        WHERE a.cartera_id=:wallet AND a.clave=:key AND t.estado='ACTIVA'"""), params).mappings().first()
    if prior:
        return prior
    inserted = db.scalar(text("""INSERT INTO gestion_interna.altas_tarjeta_mp(cartera_id,clave)
        VALUES (:wallet,:key) ON CONFLICT DO NOTHING RETURNING clave"""), params)
    path = f"/v1/customers/{external_id(customer)}/cards"
    if inserted is None:
        card = db.scalar(text("""SELECT referencia_confirmar FROM gestion_interna.altas_tarjeta_mp
            WHERE cartera_id=:wallet AND clave=:key AND tarjeta_id IS NULL"""), params)
        if not card:
            db.rollback()
            raise HTTPException(409, "Alta de tarjeta pendiente de conciliación")
        db.commit()
    else:
        db.commit()
        result = mercado_pago.request("POST", path, json={"token": data.token.get_secret_value()}, profile=profile)
        card = external_id(result.get("id"))
        db.execute(text("""UPDATE gestion_interna.altas_tarjeta_mp SET referencia_confirmar=:card
            WHERE cartera_id=:wallet AND clave=:key"""), {**params, "card": card})
        db.commit()
    verified = mercado_pago.request("GET", path + "/" + card, profile=profile)
    verify_card_owner(verified, card, customer, profile=profile)
    metadata = verified.get("payment_method")
    if (external_id(verified.get("id")) != card or not isinstance(metadata, dict)
            or not re.fullmatch(r"[a-z][a-z0-9_]{1,39}", str(metadata.get("id", "")))
            or not re.fullmatch(r"[0-9]{4}", str(verified.get("last_four_digits", "")))
            or type(verified.get("expiration_month")) is not int or not 1 <= verified["expiration_month"] <= 12
            or type(verified.get("expiration_year")) is not int or not 2000 <= verified["expiration_year"] <= 9999):
        raise HTTPException(503, "Metadatos de tarjeta sin confirmar")
    saved = db.execute(text("""INSERT INTO gestion_interna.tarjetas_mp
        (id,cartera_id,tarjeta_externa,marca,ultimos_cuatro,mes,anio,estado)
        VALUES (:id,:wallet,:card,:brand,:digits,:month,:year,'ACTIVA')
        ON CONFLICT (cartera_id,tarjeta_externa) DO UPDATE SET actualizada=now()
        WHERE tarjetas_mp.estado='ACTIVA'
        RETURNING id,tarjeta_externa AS tarjeta_sdk,marca,ultimos_cuatro,mes,anio,predeterminada,estado"""), {
        **params, "id": uuid4(), "card": card, "brand": metadata["id"], "digits": verified["last_four_digits"],
        "month": verified["expiration_month"], "year": verified["expiration_year"]}).mappings().first()
    if not saved:
        raise HTTPException(409, "Referencia de tarjeta en revisión")
    db.execute(text("""UPDATE gestion_interna.altas_tarjeta_mp SET tarjeta_id=:id,referencia_confirmar=NULL
        WHERE cartera_id=:wallet AND clave=:key"""), {**params, "id": saved.id})
    db.commit()
    return saved


@router.delete("/movil/cartera/tarjetas/{card_id}", status_code=204, dependencies=[Depends(wallet_enabled)])
def delete_card(card_id: UUID, db: DbSession, actor: ClientUser):
    profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_API", for_creation=False)
    params = {"wallet": wallet_for(db, actor, profile=profile, lock=True), "card": card_id}
    row = db.execute(text("""SELECT t.estado,t.tarjeta_externa,c.cliente_externo FROM gestion_interna.tarjetas_mp t
        JOIN gestion_interna.carteras_mp c ON c.id=t.cartera_id
        WHERE c.id=:wallet AND t.id=:card FOR UPDATE OF t"""), params).mappings().first()
    if not row:
        raise HTTPException(404, "Tarjeta no encontrada")
    if row.estado == "ELIMINADA":
        return
    path = f"/v1/customers/{external_id(row.cliente_externo)}/cards/{external_id(row.tarjeta_externa)}"
    if row.estado == "ACTIVA":
        db.execute(text("""UPDATE gestion_interna.tarjetas_mp SET estado='ELIMINACION_INCIERTA',
            predeterminada=false,actualizada=now() WHERE id=:card AND cartera_id=:wallet"""), params)
        db.commit()
        result = mercado_pago.request("DELETE", path, profile=profile)
        verify_card_owner(result, row.tarjeta_externa, row.cliente_externo, profile=profile)
    else:
        db.commit()
        # Confirma primero que el cliente remoto sigue accesible con esta cuenta.
        customer = mercado_pago.request("GET", f"/v1/customers/{external_id(row.cliente_externo)}", profile=profile)
        if external_id(customer.get("id")) != row.cliente_externo:
            raise HTTPException(503, "Cliente externo pendiente de conciliación")
        if row.tarjeta_externa in confirmed_cards(external_id(row.cliente_externo), profile=profile):
            raise HTTPException(409, "Eliminación pendiente de conciliación")
    db.execute(text("""UPDATE gestion_interna.tarjetas_mp SET estado='ELIMINADA',actualizada=now()
        WHERE id=:card AND cartera_id=:wallet"""), params)
    db.commit()


@router.get("/movil/cartera/tarjetas", response_model=list[SavedCard],
            dependencies=[Depends(wallet_enabled)])
def cards(db: DbSession, actor: ClientUser):
    profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_API", for_creation=False)
    wallet = wallet_for(db, actor, profile=profile)
    rows = db.execute(text("""SELECT id, tarjeta_externa AS tarjeta_sdk, marca, ultimos_cuatro, mes, anio, predeterminada, estado
        FROM gestion_interna.tarjetas_mp WHERE cartera_id=:wallet AND estado <> 'ELIMINADA'
        ORDER BY predeterminada DESC, creada, id"""), {"wallet": wallet}).mappings().all()
    if not rows:
        return []
    customer = external_id(db.scalar(text("SELECT cliente_externo FROM gestion_interna.carteras_mp WHERE id=:wallet"),
                                     {"wallet":wallet}))
    db.commit()
    confirmed = confirmed_cards(customer, profile=profile)
    return [row for row in rows if row.tarjeta_sdk in confirmed or row.estado == "ELIMINACION_INCIERTA"]


@router.put("/movil/cartera/tarjetas/{card_id}/predeterminada", response_model=SavedCard,
            dependencies=[Depends(wallet_enabled)])
def default_card(card_id: UUID, db: DbSession, actor: ClientUser):
    return set_default(db, actor, card_id)


@atomic
def set_default(db, actor, card_id):
    profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_API", for_creation=False)
    params = {"wallet": wallet_for(db, actor, profile=profile, lock=True), "card": card_id}
    eligible = db.scalar(text("""SELECT id FROM gestion_interna.tarjetas_mp
        WHERE cartera_id=:wallet AND id=:card AND estado='ACTIVA'
        AND (anio, mes) >= (extract(year FROM current_date), extract(month FROM current_date))
        FOR UPDATE"""), params)
    if eligible is None:
        raise HTTPException(404, "Tarjeta activa no encontrada")
    db.execute(text("""UPDATE gestion_interna.tarjetas_mp SET predeterminada=false, actualizada=now()
        WHERE cartera_id=:wallet AND predeterminada AND id<>:card"""), params)
    return db.execute(text("""UPDATE gestion_interna.tarjetas_mp SET predeterminada=true, actualizada=now()
        WHERE cartera_id=:wallet AND id=:card
        RETURNING id, tarjeta_externa AS tarjeta_sdk, marca, ultimos_cuatro, mes, anio, predeterminada, estado"""), params).mappings().one()


@router.get("/movil/pagos/capacidades", response_model=PaymentCapabilities)
def capabilities(actor: ClientUser) -> PaymentCapabilities:
    # La presentación del challenge en Android sigue pendiente de homologación.
    # Cambiar la configuración por sí solo no habilita captura ni tokenización.
    actor_id = getattr(actor, "id", None)
    native_profile, _ = PaymentProfileRegistry.diagnose(settings, "CHECKOUT_API")
    pro_profile, _ = PaymentProfileRegistry.diagnose(settings, "CHECKOUT_PRO")
    # En los ambientes protegidos solo se anuncian productos con identidad Sandbox fijada.
    native_sandbox = sandbox_identity.offered(settings, native_profile)
    native_ok = settings.native_payments_available_for(actor_id) and native_sandbox
    saved_ok = settings.saved_cards_available_for(actor_id) and native_sandbox
    return PaymentCapabilities(
        checkout_pro=settings.mercado_pago_enabled and sandbox_identity.offered(settings, pro_profile),
        pagos_nativos=native_ok,
        tarjetas_guardadas=saved_ok,
        marcas=["visa", "master"] if native_ok else [],
        autenticacion_adicional="3DS_2_0" if native_ok and three_ds.MOBILE_VALIDATED else "NO_DISPONIBLE",
        public_key=native_profile.public_key if (native_ok or saved_ok) and native_profile is not None else None,
    )


class FinancialContext(StrictModel):
    contexto: str


class Resolution(FinancialContext):
    clave: UUID
    pedido_id: int | None
    estado: Literal["CERRADA_SIN_ENVIO"] = "CERRADA_SIN_ENVIO"
    accion: Literal["SOLICITAR_CONSENTIMIENTO"] = "SOLICITAR_CONSENTIMIENTO"
    puede_reintentar: Literal[True] = True
    importe: str | None
    moneda: Literal["MXN"] | None


ContextHeader = Annotated[str, Header(alias="X-Financial-Context", pattern="^[a-f0-9]{64}$")]
OriginalKey = Annotated[UUID, Header(alias="Idempotency-Key")]


@router.get("/movil/pagos/contexto", response_model=FinancialContext)
def financial_context(actor: ClientUser):
    if not settings.native_payments_available_for(actor.id):
        wallet_enabled(actor)
    profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_API")
    return FinancialContext(contexto=financial_keys.context(actor, profile))


def resolution_profile(db, actor, context):
    profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_API")
    financial_keys.verify_context(actor, profile, context)
    limit = rate_limit_repository.record_attempt(
        db, key=f"resolve_mp:{actor.id}", limit=12, window_seconds=60)
    if not limit.allowed:
        raise HTTPException(429, "Demasiadas solicitudes", headers={"Retry-After": str(limit.retry_after)})
    return profile


@router.post("/movil/pedidos/{oid}/pagos-nativos/resolucion", response_model=Resolution,
             dependencies=[Depends(native_enabled)])
def resolve_payment(oid: PositiveID, db: DbSession, actor: ClientUser, key: OriginalKey, context: ContextHeader):
    profile = resolution_profile(db, actor, context)
    return close_payment(db, actor, profile, key, oid)


@atomic
def close_payment(db, actor, profile, key, oid):
    cid = own_customer(db, actor).id
    order, sale, mobile = load(db, oid)
    if order.cliente_id != cid:
        raise HTTPException(404, "Pedido no encontrado")
    if db.scalar(select(IdempotencyRecord.id).where(
            IdempotencyRecord.operacion == "checkout_api", IdempotencyRecord.clave == str(key)).limit(1)):
        raise HTTPException(409, "Consultar el intento original")
    checkout.payable(db, order, sale, mobile)
    checkout.check_native_history(db, sale, profile)
    financial_keys.decide(db, actor, profile, key, oid, close=True)
    return Resolution(contexto=financial_keys.context(actor, profile), clave=key, pedido_id=oid,
                      importe=format(sale.total, ".2f"), moneda="MXN")


@router.post("/movil/cartera/tarjetas/resolucion", response_model=Resolution,
             dependencies=[Depends(wallet_enabled)])
def resolve_enrollment(db: DbSession, actor: ClientUser, key: OriginalKey, context: ContextHeader):
    profile = resolution_profile(db, actor, context)
    return close_enrollment(db, actor, profile, key)


@atomic
def close_enrollment(db, actor, profile, key):
    cid = own_customer(db, actor).id
    financial_keys.decide(db, actor, profile, key, None, close=True)
    wallet = wallet_for(db, actor, profile=profile, lock=True)
    if db.scalar(text("""SELECT 1 FROM gestion_interna.carteras_mp
            WHERE cliente_id=:cid AND comercio=:comercio AND ambiente=:ambiente AND estado<>'ACTIVA'
            UNION ALL SELECT 1 FROM gestion_interna.altas_tarjeta_mp
            WHERE clave=:key OR (cartera_id=:wallet AND tarjeta_id IS NULL) LIMIT 1"""),
            {"cid": cid, "comercio": profile.collector_id, "ambiente": profile.environment,
             "wallet": wallet, "key": key}):
        raise HTTPException(409, "Consultar la cartera y el alta original")
    return Resolution(contexto=financial_keys.context(actor, profile), clave=key, pedido_id=None,
                      importe=None, moneda=None)
