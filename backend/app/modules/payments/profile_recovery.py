"""Supervised, operation-specific Sandbox cutover. No public mutation endpoint."""
from hashlib import sha256
from uuid import UUID
import json
import re

from fastapi import HTTPException
from sqlalchemy import select, text, update

from app.core.config import settings
from app.core.payment_profiles import LEGACY_APP, SANDBOX_APP, SANDBOX_SELLER, PaymentProfileRegistry
from app.modules.mobile.model import mp_attempt, mp_event, mp_keys
from app.modules.mobile.operations import load
from app.modules.users.model import User
from app.shared.commerce import atomic, own_customer
from app.shared.commerce_models import CommercialEvent, IdempotencyRecord
from . import mercado_pago, mp_orders
from .model import Payment


def sandbox(profile):
    return (settings.app_env, profile.product, profile.environment, profile.collector_id,
            profile.application_id) == ("staging", "CHECKOUT_API", "test", SANDBOX_SELLER, SANDBOX_APP)


def require(ok):
    if not ok:
        raise HTTPException(409, "Evidencia de recuperación insuficiente o incompatible")


def digest(*parts):
    return sha256(json.dumps(parts, sort_keys=True, default=str).encode()).hexdigest()


def audit(db, kind, rid, outcome, binding, evidence):
    require(re.fullmatch("[0-9a-f]{64}", evidence))
    db.add(CommercialEvent(recurso=kind, recurso_id=rid, origen="SISTEMA",
                           anterior=str(LEGACY_APP), estado=outcome,
                           motivo=f"{binding}:{evidence}"))
    db.flush()


def approved(db, kind, rid, outcome, binding):
    return db.scalar(select(CommercialEvent.id).where(
        CommercialEvent.recurso == kind, CommercialEvent.recurso_id == rid,
        CommercialEvent.origen == "SISTEMA", CommercialEvent.anterior == str(LEGACY_APP),
        CommercialEvent.estado == outcome, CommercialEvent.motivo.startswith(binding + ":")
    ).limit(1)) is not None


def original(db, profile, uid, oid, key, context):
    require(sandbox(profile) and uid in settings.mercado_pago_native_qa_allowlist
            and str(UUID(str(key))) == str(key) and re.fullmatch("[0-9a-f]{64}", context))
    actor = db.get(User, uid)
    require(actor and actor.activo)
    cid = own_customer(db, actor).id
    record = db.execute(select(mp_keys).where(mp_keys.c.clave == str(key)).with_for_update()).mappings().one_or_none()
    require(record and not record.cerrada and record.huella and record.usuario_id == uid
            and record.pedido_id == oid and record.contexto == context)
    return actor, cid


def payment_binding(db, row, profile):
    pid = row["pago_id"]
    payment = db.get(Payment, pid)
    key = db.execute(select(mp_keys).join(IdempotencyRecord,
        (IdempotencyRecord.clave == mp_keys.c.clave) &
        (IdempotencyRecord.usuario_id == mp_keys.c.usuario_id)).where(
            IdempotencyRecord.operacion == "checkout_api", IdempotencyRecord.recurso_id == pid,
            mp_keys.c.cerrada.is_(False))).mappings().one_or_none()
    if not key:
        return None
    return digest(profile.financial_context, key.clave, key.usuario_id, key.pedido_id,
                  key.contexto, key.huella, pid, payment.venta_id, payment.moneda,
                  format(payment.monto, ".2f"), row["referencia"], row["clave_orden"],
                  row["solicitud_orden"], row["orden_externa"], payment.proveedor_payment_id)


def compatible(db, row, profile):
    request = row.get("solicitud_orden")
    context = request.get("contexto") if isinstance(request, dict) else None
    if profile.matches_context(context):
        return True
    if (not sandbox(profile) or row["producto"] != "CHECKOUT_API" or not row["orden_externa"]
            or context != dict(profile.financial_context, aplicacion=LEGACY_APP)):
        return False
    binding = payment_binding(db, row, profile)
    return bool(binding and approved(db, "MP_PERFIL", row["pago_id"], "VERIFICADO", binding))


@atomic
def recover_order(db, *, uid, oid, pid, key, context, order_id, transaction_id, evidence):
    """Caller provides independently verified IDs. Only provider GETs are allowed."""
    from . import checkout
    profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_API")
    original(db, profile, uid, oid, key, context)
    require(re.fullmatch("[0-9a-f]{64}", evidence))
    row = checkout.attempt(db, pid)
    pay = db.get(Payment, pid)
    require(row["producto"] == "CHECKOUT_API" and row["clave_orden"]
            and row["solicitud_orden"]["contexto"] == dict(profile.financial_context, aplicacion=LEGACY_APP))
    created = pay.created_at
    db.commit()
    remote, data = mp_orders.obtain(row, first_send=False, created_at=created, profile=profile)
    payments = remote.transactions.payments
    require(re.fullmatch("[A-Za-z0-9_-]{1,64}", transaction_id))
    require(remote.id == order_id and len(payments) == 1 and payments[0].id == transaction_id
            and payments[0].amount == remote.total_amount and remote.payment_state() != "DESCONOCIDO")
    _, cid = original(db, profile, uid, oid, key, context)
    order, sale, _ = load(db, oid)
    pay = db.get(Payment, pid, populate_existing=True)
    current = checkout.attempt(db, pid)
    require(current == row and order.cliente_id == sale.cliente_id == cid and pay.venta_id == sale.id
            and pay.moneda == "MXN" and pay.monto == sale.total == order.total == remote.total_amount
            and pay.referencia == row["referencia"] and db.scalar(select(IdempotencyRecord.id).where(
                IdempotencyRecord.clave == str(key), IdempotencyRecord.usuario_id == uid,
                IdempotencyRecord.operacion == "checkout_api", IdempotencyRecord.recurso_id == pid)))
    if not compatible(db, current, profile):
        require(current["estado"] == "CONCILIACION" and not current["orden_externa"]
                and not current["actualizado"] and not pay.proveedor_payment_id
                and not db.scalar(select(mp_event.c.resultado).where(mp_event.c.pago_externo == order_id)))
        db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == pid).values(orden_externa=order_id))
        pay.proveedor_payment_id = transaction_id
        db.flush()
        binding = payment_binding(db, checkout.attempt(db, pid), profile)
        require(binding)
        audit(db, "MP_PERFIL", pid, "VERIFICADO", binding, evidence)
    require(pay.proveedor_payment_id == transaction_id)
    checkout.apply_payment(db, remote.id, data, expected_product="CHECKOUT_API", profile=profile)


@atomic
def recover_wallet(db, *, uid, wid, key, context, evidence, decision, customer=None):
    """Decision requires the original provider response or explicit provider attestation."""
    from .native_routes import external_id
    profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_API")
    actor, cid = original(db, profile, uid, None, key, context)
    params = dict(wid=wid, cid=cid, seller=profile.collector_id, app=profile.application_id)
    row = db.execute(text("""SELECT aplicacion,estado FROM gestion_interna.carteras_mp
        WHERE id=:wid AND cliente_id=:cid AND comercio=:seller AND ambiente='test'
        AND cliente_externo IS NULL FOR UPDATE"""), params).first()
    require(row and row.estado == "CREANDO" and row.aplicacion == LEGACY_APP)
    require(not db.scalar(text("""SELECT EXISTS (
        SELECT FROM gestion_interna.altas_tarjeta_mp WHERE cartera_id=:wid OR clave=:key
        UNION ALL SELECT FROM gestion_interna.tarjetas_mp WHERE cartera_id=:wid)"""),
        dict(params, key=UUID(str(key)))))
    require(db.scalar(select(mp_keys.c.clave).where(
        mp_keys.c.usuario_id == uid, mp_keys.c.pedido_id.is_(None), mp_keys.c.contexto == context,
        mp_keys.c.cerrada.is_(False), mp_keys.c.clave != str(key)).limit(1)) is None)
    require(re.fullmatch("[0-9a-f]{64}", evidence))
    if decision == "CUSTOMER_VERIFICADO":
        customer = external_id(customer)
        remote = mercado_pago.request("GET", f"/v1/customers/{customer}", profile=profile)
        require(actor.email and remote.get("email") == actor.email and external_id(remote.get("id")) == customer
                and str(remote.get("user_id")) == str(profile.collector_id)
                and ("application_id" not in remote or str(remote["application_id"]) == str(profile.application_id)))
        state = "ACTIVA"
    else:
        require(decision == "NO_CREADO_POR_MP" and customer is None)
        state = "INCIERTA"
    # Only the operational wallet changes. Preserve the original key and its provenance.
    audit(db, "MP_CARTERA", wid, decision, digest(uid, cid, str(key), context, customer,
          profile.financial_context), evidence)
    audit(db, "MP_ALTA", wid, "SIN_ENVIO_TARJETA",
          digest(uid, cid, str(key), context, profile.financial_context), evidence)
    db.execute(text("""UPDATE gestion_interna.carteras_mp SET estado=:state,aplicacion=:app,
        cliente_externo=:customer WHERE id=:wid"""), dict(params, state=state, customer=customer))
    if state == "INCIERTA":
        audit(db, "MP_REINICIO", wid, "AUTORIZADO", digest(cid, profile.financial_context), evidence)


def enrollment_not_sent(db, actor, key, profile):
    if not sandbox(profile):
        return False
    cid = own_customer(db, actor).id
    wid = db.scalar(text("""SELECT id FROM gestion_interna.carteras_mp WHERE cliente_id=:cid
        AND comercio=:comercio AND ambiente=:ambiente AND aplicacion=:aplicacion"""),
        dict(cid=cid, **profile.financial_context))
    context = db.scalar(select(mp_keys.c.contexto).where(
        mp_keys.c.usuario_id == actor.id, mp_keys.c.clave == str(key),
        mp_keys.c.cerrada.is_(False), mp_keys.c.pedido_id.is_(None)))
    return bool(wid and context and approved(db, "MP_ALTA", wid, "SIN_ENVIO_TARJETA",
                digest(actor.id, cid, str(key), context, profile.financial_context)))


def claim_restart(db, wid, cid, profile):
    if not sandbox(profile) or not approved(db, "MP_REINICIO", wid, "AUTORIZADO",
                                            digest(cid, profile.financial_context)):
        return None
    if approved(db, "MP_REINICIO", wid, "CONSUMIDO", digest(cid, profile.financial_context)):
        return None
    audit(db, "MP_REINICIO", wid, "CONSUMIDO", digest(cid, profile.financial_context),
          digest("claim", wid, cid))
    return db.scalar(text("""UPDATE gestion_interna.carteras_mp SET estado='CREANDO'
        WHERE id=:wid AND cliente_id=:cid AND comercio=:comercio AND ambiente=:ambiente
        AND aplicacion=:aplicacion AND estado='INCIERTA' AND cliente_externo IS NULL RETURNING id"""),
        dict(wid=wid, cid=cid, **profile.financial_context))
