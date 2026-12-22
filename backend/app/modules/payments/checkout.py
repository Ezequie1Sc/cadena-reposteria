"""Intentos de Checkout Pro asociados a la venta reservada por el checkout móvil."""
from datetime import datetime, timezone
from decimal import Decimal
from uuid import NAMESPACE_URL, uuid4, uuid5

from fastapi import HTTPException
from sqlalchemy import func, insert, select, update

from app.core.config import settings
from app.core.payment_profiles import PaymentProfileRegistry
from app.modules.mobile.model import dispatch, mp_attempt, mp_event
from app.modules.mobile.operations import event, load, ticket
from app.modules.orders.model import Order, OrderDetail
from app.modules.payments.model import Payment, PaymentMethod
from app.modules.sales.model import Sale
from app.shared.commerce_models import IdempotencyRecord
from app.shared.commerce import (atomic, begin_idempotency, expired, finish_idempotency,
                                 own_customer, record, utcnow)
from . import mercado_pago as provider
from . import financial_keys, mp_orders, profile_recovery
from app.core import sandbox_identity


def enabled():
    return PaymentProfileRegistry.resolve(settings, "CHECKOUT_PRO", for_creation=True)


def attempt(db, pid):
    return db.execute(select(mp_attempt).where(mp_attempt.c.pago_id == pid)).mappings().one()


def needs_review(db, sale_id):
    unresolved = select(mp_event.c.pago_externo).join(Payment, Payment.id == mp_event.c.pago_id).where(
        Payment.venta_id == sale_id, mp_event.c.resuelto_por.is_(None),
        mp_event.c.resultado.in_(["PAGO_ADICIONAL", "APROBACION_NO_APLICABLE", "REVISION_FINANCIERA",
                                  "DATOS_DISCREPANTES"]))
    return db.scalar(unresolved.limit(1)) is not None


def _save_window(db, pid, window):
    """Serializar con la recuperación y conservar la ventana al reutilizar la URL."""
    if window is None:
        return
    request = db.scalar(select(mp_attempt.c.solicitud_orden).where(mp_attempt.c.pago_id == pid).with_for_update())
    key = mp_orders.CHECKOUT_WINDOW
    merged = mp_orders.merge_window(request.get(key), window)
    if merged != request.get(key):
        db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == pid).values(
            solicitud_orden={**request, key: merged}))


def overview(db, pid):
    row = attempt(db, pid)
    pay = db.get(Payment, pid, populate_existing=True)
    sale = db.get(Sale, pay.venta_id, populate_existing=True)
    order = db.get(Order, sale.pedido_id, populate_existing=True)
    if sale.estado == "CONFIRMADA":
        reservation = "APLICADA"
    elif sale.estado == "CANCELADA":
        reservation = "CERRADA"
    elif expired(sale.vence_at):
        reservation = "VENCIDA"
    else:
        reservation = "ACTIVA"
    url = None
    due = pay.fecha_vencimiento
    window = None
    if row["producto"] == "CHECKOUT_PRO" and row["clave_orden"]:
        window = (row["solicitud_orden"] or {}).get(mp_orders.CHECKOUT_WINDOW)
        if window and "end" in window:
            limits = [datetime.fromisoformat(window["end"])]
            limits.extend(d.replace(tzinfo=d.tzinfo or timezone.utc) for d in (due, sale.vence_at) if d)
            due = min(limits)
    if needs_review(db, pay.venta_id):
        action = "REVISION"
    elif pay.estado not in {"PENDIENTE", "EN_PROCESO"}:
        action = "FINALIZAR"
    elif row["estado"] == "CONCILIACION" or reservation == "CERRADA":
        action = "REVISION"
    elif expired(pay.fecha_vencimiento) or reservation == "VENCIDA":
        action = "RESERVA_VENCIDA"
    elif pay.estado == "EN_PROCESO":
        action = "CONSULTAR"
    elif not mp_orders.window_allows_open(window):
        action = "CONSULTAR"
    elif row["checkout_url"]:
        try:
            url = provider.checkout_link(row["checkout_url"])
        except HTTPException:
            action = "REVISION"
        else:
            action = "ABRIR_CHECKOUT"
    else:
        action = "RECUPERAR_CHECKOUT"
    return dict(pago_id=pid, estado=pay.estado, estado_checkout=row["estado"],
                checkout_url=url, vence=due, accion=action,
                estado_pedido=order.estado, estado_reserva=reservation)


def check_native_history(db, sale, profile):
    # Un intento histórico incierto o de otro perfil impide autorizar un pago nuevo.
    rows = db.execute(select(Payment, mp_attempt.c.producto, mp_attempt.c.solicitud_orden,
                             mp_attempt.c.estado.label("intento"))
                      .outerjoin(mp_attempt, mp_attempt.c.pago_id == Payment.id)
                      .where(Payment.venta_id == sale.id))
    for pay, product, request, state in rows:
        if (pay.moneda != "MXN" or pay.monto != sale.total
                or pay.estado not in {"RECHAZADO", "CANCELADO"} or state != pay.estado
                or product != "CHECKOUT_API" or not isinstance(request, dict)
                or not profile_recovery.compatible(db, attempt(db, pay.id), profile)):
            raise HTTPException(409, "Historial financiero incompatible")


def payable(db, order, sale, mobile):
    oid = order.id
    if (mobile["fase"] != "RECIBIDO" or sale.cliente_id != order.cliente_id
            or sale.sucursal_id != order.sucursal_id or mobile["oferta"]["metodo"] != "MERCADO_PAGO" or order.estado != "PENDIENTE"
            or sale.estado != "PENDIENTE" or not sale.vence_at or expired(sale.vence_at)
            or sale.total != order.total or sale.total != Decimal(mobile["oferta"]["total"])):
        raise HTTPException(409, "Pedido sin reserva pagable")
    subtotal = db.scalar(select(func.sum(OrderDetail.precio_unitario * OrderDetail.cantidad
                                         - OrderDetail.descuento)).where(OrderDetail.pedido_id == oid))
    if subtotal is None or subtotal - order.descuento + Decimal(mobile["oferta"]["envio"]) != sale.total:
        raise HTTPException(409, "Los detalles del pedido no coinciden con la reserva")
    method = db.scalar(select(PaymentMethod.id).where(PaymentMethod.codigo == "MERCADO_PAGO",
                                                      PaymentMethod.activo))
    if not method:
        raise HTTPException(409, "Método no disponible")
    if needs_review(db, sale.id):
        raise HTTPException(409, "El pedido tiene un pago en conciliación")
    payment = db.scalar(select(Payment).where(Payment.venta_id == sale.id,
                         Payment.estado.in_(["PENDIENTE", "EN_PROCESO", "APROBADO"])))
    return method, payment


@atomic
def reserve(db, actor, oid, key, *, native_intent=None, profile=None, token=None):
    cid = own_customer(db, actor).id
    order, sale, mobile = load(db, oid)
    if cid != order.cliente_id:
        raise HTTPException(404, "Pedido no encontrado")
    native = native_intent is not None
    product = "CHECKOUT_API" if native else "CHECKOUT_PRO"
    active_profile = profile or PaymentProfileRegistry.resolve(settings, product, for_creation=True)
    scope = "checkout_api" if native else "checkout_mp"
    fingerprint = {"pedido": oid}
    if native:
        fingerprint.update(native_intent)
    prior, digest = begin_idempotency(db, actor, scope, key, fingerprint)
    if prior:
        prior_row = attempt(db, prior)
        prior_ctx = (prior_row["solicitud_orden"] or {}).get("contexto") if isinstance(prior_row["solicitud_orden"], dict) else None
        if native and not profile_recovery.compatible(db, prior_row, active_profile):
            raise HTTPException(409, "Contexto financiero pendiente de revisión")
        if not native and prior_ctx is not None and not active_profile.matches_context(prior_ctx):
            raise HTTPException(409, "Contexto financiero pendiente de revisión")
        return prior, False
    method, payment = payable(db, order, sale, mobile)
    if native:
        check_native_history(db, sale, active_profile)
        if db.scalar(select(IdempotencyRecord.id).where(
                IdempotencyRecord.operacion == scope, IdempotencyRecord.clave == key).limit(1)):
            raise HTTPException(409, "Referencia financiera incompatible")
    if native and not financial_keys.decide(db, actor, active_profile, key, oid, token=token):
        raise HTTPException(409, "Intento sin correspondencia verificable")
    new = payment is None
    if new and not native and not actor.email:
        raise HTTPException(409, "Se requiere correo del cliente")
    if new:
        ref = "dg-" + uuid4().hex
        payment = Payment(venta_id=sale.id, metodo_pago_id=method, monto=sale.total,
                          proveedor="MERCADO_PAGO", referencia=ref, fecha_vencimiento=sale.vence_at)
        db.add(payment)
        db.flush()
        fields = ({"clave_orden": str(uuid4()), "solicitud_orden": {"total_amount": format(sale.total, ".2f"),
                                                                   "contexto": active_profile.financial_context}}
                  if native else mp_orders.creation_fields(ref, oid, sale.total, sale.vence_at, profile=active_profile,
                                               payer_email=actor.email))
        db.execute(insert(mp_attempt).values(pago_id=payment.id, referencia=ref, estado="CREANDO",
                   producto=product, **fields))
        record(db, "PAGO", payment, actor)
    elif (payment.proveedor != "MERCADO_PAGO" or native
          or attempt(db, payment.id)["producto"] != "CHECKOUT_PRO"):
        raise HTTPException(409, "Otro pago activo")
    finish_idempotency(db, actor, scope, key, digest, payment.id)
    return payment.id, new


def start(db, actor, oid, key):
    profile = enabled()
    pid, first_send = reserve(db, actor, oid, key, profile=profile)
    row = attempt(db, pid)
    pay = db.get(Payment, pid)
    sale = db.get(Sale, pay.venta_id)
    if (row["checkout_url"] or pay.estado != "PENDIENTE" or expired(pay.fecha_vencimiento)
            or expired(sale.vence_at) or row["estado"] == "CONCILIACION" or sale.estado != "PENDIENTE"):
        return overview(db, pid)
    ref = row["referencia"]
    if needs_review(db, pay.venta_id):
        return overview(db, pid)
    created_at = pay.created_at
    db.commit()
    if row["clave_orden"]:
        provider.logger.info("event=checkout_order_request pedido_id=%s pago_id=%s known_order=%s",
                             oid, pid, bool(row["orden_externa"]))
        try:
            order, data = mp_orders.obtain(row, first_send=first_send, created_at=created_at, profile=profile)
        except HTTPException:
            if not first_send and not row["orden_externa"]:
                db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == pid,
                           mp_attempt.c.orden_externa.is_(None), mp_attempt.c.estado == "CREANDO")
                           .values(estado="CONCILIACION"))
                db.commit()
            raise
        saved = db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == pid,
            mp_attempt.c.orden_externa.is_(None) | (mp_attempt.c.orden_externa == order.id)
        ).values(orden_externa=order.id))
        if not saved.rowcount:
            raise HTTPException(503, "Identidad de order inconsistente")
        _save_window(db, pid, order.checkout_window)
        db.commit()
        if order.status != "created" or order.total_paid_amount or order.transactions.payments:
            apply_payment(db, order.id, data, profile=profile)
            return overview(db, pid)
        if not order.can_open:
            return overview(db, pid)
        link = provider.checkout_link(data.get("checkout_url"))
        provider.logger.info("event=checkout_url_validation pedido_id=%s pago_id=%s result=valid", oid, pid)
        db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == pid,
                   mp_attempt.c.orden_externa == order.id,
                   mp_attempt.c.estado.in_(["CREANDO", "PENDIENTE", "CONCILIACION"])).values(checkout_url=link))
    else:
        matches = provider.request("GET", "/checkout/preferences/search",
                                   params={"external_reference": ref}, profile=profile).get("elements", [])
        if (not isinstance(matches, list) or len(matches) != 1 or not isinstance(matches[0], dict)
                or matches[0].get("external_reference") != ref
                or not isinstance(matches[0].get("id"), str) or not 0 < len(matches[0]["id"]) <= 160):
            raise HTTPException(503, "Preferencia pendiente de conciliación", headers={"Retry-After": "15"})
        from urllib.parse import quote
        data = provider.request("GET", "/checkout/preferences/" + quote(str(matches[0]["id"]), safe=""), profile=profile)
        if (data.get("id") != matches[0]["id"] or data.get("external_reference") != ref
                or str(data.get("collector_id")) != str(profile.collector_id)
                or not sandbox_identity.application_confirmed(settings, profile, data.get("client_id"))
                or not isinstance(data.get("id"), str) or not 0 < len(data["id"]) <= 160):
            raise HTTPException(503, "Preferencia no verificable")
        db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == pid).values(
            preferencia=data["id"], checkout_url=provider.checkout_link(data.get("init_point"))))
    db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == pid, mp_attempt.c.estado.in_(["CREANDO","CONCILIACION"]))
               .values(estado="PENDIENTE"))
    db.commit()
    return overview(db, pid)


STATES = {"pending": "PENDIENTE", "in_process": "EN_PROCESO", "in_mediation": "EN_DISPUTA",
          "authorized": "AUTORIZADO", "approved": "APROBADO", "rejected": "RECHAZADO",
          "cancelled": "CANCELADO", "refunded": "REEMBOLSADO", "charged_back": "CONTRACARGO"}


def recoverable_reservation(db, order, sale, mobile, pay):
    from app.modules.branches.model import Branch
    from app.modules.inventory.commercial import move_stock
    from app.modules.products.model import Product
    from app.modules.tickets.model import Ticket
    from app.shared.commerce_models import CommercialEvent

    if (mobile["oferta"]["modalidad"] != "RECOGIDA" or sale.tipo != "EN_LINEA"
            or order.sucursal_id != sale.sucursal_id or order.cliente_id != sale.cliente_id
            or not sale.detalles or db.scalar(select(Ticket.id).where(Ticket.venta_id == sale.id))):
        return False
    products = {d.producto_id for d in sale.detalles}
    if (not db.scalar(select(Branch.activo).where(Branch.id == sale.sucursal_id).with_for_update(read=True))
            or set(db.scalars(select(Product.id).where(Product.id.in_(products), Product.activo)
                              .order_by(Product.id).with_for_update(read=True))) != products):
        return False
    if (order.estado == "PENDIENTE" and sale.estado == "PENDIENTE" and mobile["fase"] == "RECIBIDO"):
        # El job aún no ha devuelto el stock; la reserva original sigue materializada.
        return expired(pay.fecha_vencimiento) and expired(sale.vence_at)
    if (order.estado, sale.estado, mobile["fase"]) != ("CANCELADO", "CANCELADA", "CANCELADO"):
        return False
    released = db.scalar(select(CommercialEvent.id).where(
        CommercialEvent.recurso == "RESERVA_MP", CommercialEvent.recurso_id == pay.id,
        CommercialEvent.estado == "LIBERADA").limit(1))
    if not released:
        return False
    try:
        with db.begin_nested():
            move_stock(db, sale.sucursal_id, sale.detalles, restore=False, resource="PEDIDO",
                       resource_id=order.id, actor_id=None)
    except HTTPException as exc:
        if exc.status_code != 409:
            raise
        return False
    return True


def attempt_profile(db, row):
    if row["producto"] == "CHECKOUT_API":
        profile = PaymentProfileRegistry.resolve(settings, "CHECKOUT_API")
        if profile_recovery.compatible(db, row, profile):
            return profile
    return PaymentProfileRegistry.resolve_for_attempt(settings, row)


def reconcile_attempt(db, pid, *, close_expired=False):
    """Consulta por identidad persistida, sin crear un checkout."""
    row = attempt(db, pid)
    profile = attempt_profile(db, row)
    if close_expired and settings.app_env == "staging":
        db.commit()
        sandbox_identity.verify(settings, profile)
    pay = db.get(Payment, pid, populate_existing=True)
    created_at, payment_id = pay.created_at, pay.proveedor_payment_id
    sale = db.get(Sale, pay.venta_id, populate_existing=True)
    close = close_expired and sale.estado == "PENDIENTE" and expired(sale.vence_at)
    can_cancel = (close and row["producto"] == "CHECKOUT_PRO" and row["clave_orden"]
                  and pay.estado == "PENDIENTE" and not pay.paid_at and not payment_id
                  and pay.referencia == row["referencia"] and pay.monto == sale.total and pay.moneda == "MXN"
                  and row["estado"] in {"CREANDO", "CONCILIACION", "PENDIENTE"}
                  and not needs_review(db, sale.id)
                  and not db.scalar(select(mp_event.c.pago_externo).where(
                      mp_event.c.pago_id == pid, mp_event.c.estado != "PENDIENTE").limit(1)))
    db.commit()
    if row["clave_orden"]:
        order, data = mp_orders.obtain(row, first_send=False, created_at=created_at, profile=profile)
        last = row["actualizado"]
        if (can_cancel and order.unpaid_creation and order.explicit_zero()
                and order.status_detail == "created"
                and (not last or order.last_updated_date >= last.replace(tzinfo=last.tzinfo or timezone.utc))):
            # Conservar la versión previa incluso si el proceso cae tras el POST.
            # Un webhook concurrente puede haber cambiado la reserva durante el GET.
            apply_payment(db, order.id, data, profile=profile)
            current = attempt(db, pid)
            current_pay = db.get(Payment, pid, populate_existing=True)
            current_sale = db.get(Sale, current_pay.venta_id, populate_existing=True)
            version = current["actualizado"]
            if (current["orden_externa"] != order.id or not version
                    or version.replace(tzinfo=version.tzinfo or timezone.utc) != order.last_updated_date
                    or current["estado"] != "PENDIENTE" or current_pay.estado != "PENDIENTE"
                    or current_pay.proveedor_payment_id or current_pay.paid_at
                    or current_sale.estado != "PENDIENTE" or not expired(current_sale.vence_at)
                    or needs_review(db, current_sale.id)):
                raise HTTPException(409, "La reserva cambió durante la conciliación")
            db.commit()
            key = str(uuid5(NAMESPACE_URL, "mercadopago/order/cancel/" + order.id))
            provider.request("POST", f"/v1/orders/{order.id}/cancel", idempotency_key=key, profile=profile)
            before_cancel = order.last_updated_date
            # Revalidar el mismo ID, referencia, comercio e importe después del POST.
            order, data = mp_orders.obtain({**row, "orden_externa": order.id}, first_send=False,
                                           created_at=created_at, profile=profile)
            if order.last_updated_date <= before_cancel and order.closed_without_charge():
                raise HTTPException(503, "Cierre de order sin versión posterior verificable")
        apply_payment(db, order.id, data, profile=profile)
        if close and order.closed_without_charge():
            return order
    else:
        if not payment_id:
            result = provider.request("GET", "/v1/payments/search",
                                      params={"external_reference": row["referencia"], "limit": 2}, profile=profile)
            items = result.get("results")
            if (not isinstance(items, list) or len(items) != 1 or not isinstance(items[0], dict)
                    or items[0].get("external_reference") != row["referencia"]
                    or not isinstance(result.get("paging"), dict)
                    or str(result["paging"].get("total")) != "1"):
                raise HTTPException(503, "Pago histórico pendiente de conciliación")
            payment_id = items[0].get("id")
        resource = str(payment_id)
        if not resource.isascii() or not resource.isdigit() or len(resource) > 32:
            raise HTTPException(503, "Identidad de pago no verificable")
        data = provider.request("GET", "/v1/payments/" + resource, profile=profile)
        if data.get("external_reference") != row["referencia"]:
            raise HTTPException(503, "Referencia de pago no verificable")
        apply_payment(db, resource, data, profile=profile)


@atomic
def apply_payment(db, resource, data, *, expected_product=None, profile=None):
    product = expected_product or (profile.product if profile is not None else "CHECKOUT_API")
    order_data = (mp_orders.parse(data, product=product, operation="conciliacion")
                  if resource.startswith("ORD") else None)
    if order_data:
        remote = provider.PaymentSnapshot(id=order_data.id, date_last_updated=order_data.last_updated_date,
            external_reference=order_data.external_reference, status=order_data.status,
            collector_id=order_data.user_id, currency_id=order_data.currency,
            transaction_amount=order_data.total_amount, transaction_amount_refunded=order_data.refunded())
    else:
        remote = provider.snapshot(data)
    if str(remote.id) != resource:
        raise HTTPException(503, "Respuesta de pago inconsistente")
    version = remote.date_last_updated
    state = order_data.payment_state() if order_data else STATES.get(remote.status, "DESCONOCIDO")
    if state == "APROBADO" and remote.transaction_amount_refunded > 0:
        state = ("REEMBOLSADO" if remote.transaction_amount_refunded >= remote.transaction_amount
                 else "REEMBOLSO_PARCIAL")
    match = db.execute(select(mp_attempt.c.pago_id, mp_attempt.c.producto, Sale.pedido_id)
        .join(Payment, Payment.id == mp_attempt.c.pago_id).join(Sale, Sale.id == Payment.venta_id)
        .where(mp_attempt.c.referencia == remote.external_reference)).first()
    if match:
        if expected_product and expected_product != match.producto:
            raise HTTPException(409, "Producto financiero incompatible")
        order, sale, mobile = load(db, match.pedido_id)
    existing = db.scalar(select(mp_event.c.resultado).where(mp_event.c.pago_externo == resource,
                                                            mp_event.c.version == version))
    if existing:
        return
    reason = "REFERENCIA_DESCONOCIDA"
    if match:
        pid = match.pago_id
        pay = db.get(Payment, pid, populate_existing=True)
        row = attempt(db, pid)
        active_profile = profile or attempt_profile(db, row)
        if active_profile.product != row["producto"]:
            raise HTTPException(409, "Producto financiero incompatible")
        solicitud = row["solicitud_orden"] or {}
        row_ctx = solicitud.get("contexto") if isinstance(solicitud, dict) else None
        if row["producto"] == "CHECKOUT_API" and not profile_recovery.compatible(db, row, active_profile):
            raise HTTPException(409, "Contexto financiero pendiente de revisión")
        if row["producto"] == "CHECKOUT_API" and not active_profile.matches_context(row_ctx):
            payments = order_data.transactions.payments if order_data else []
            if (resource != row["orden_externa"] or len(payments) != 1
                    or payments[0].id != pay.proveedor_payment_id or payments[0].amount != pay.monto):
                raise HTTPException(409, "Transacción histórica incompatible")
        if row["producto"] == "CHECKOUT_PRO" and row_ctx is not None and not active_profile.matches_context(row_ctx):
            raise HTTPException(409, "Contexto financiero pendiente de revisión")
        last = row["actualizado"]
        associated = (remote.collector_id == active_profile.collector_id
                      and str((remote.metadata or {}).get("pedido_id", order.id)) == str(order.id)
                      and remote.currency_id == pay.moneda == "MXN"
                      and remote.transaction_amount == pay.monto == sale.total == order.total)
        external_payment = resource
        if order_data:
            payments = order_data.transactions.payments
            external_payment = payments[0].id if len(payments) == 1 else None
            merchant_ok = (order_data.native_merchant_matches(active_profile) if row["producto"] == "CHECKOUT_API"
                           else order_data.merchant_matches(active_profile))
            associated = (associated and bool(row["clave_orden"]) and merchant_ok
                          and row["orden_externa"] in (None, resource))
            if associated and row["producto"] == "CHECKOUT_PRO":
                _save_window(db, pid, mp_orders.checkout_window_from_response(data))
            if associated and not row["orden_externa"]:
                db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == pid).values(orden_externa=resource))
        else:
            associated = associated and row["clave_orden"] is None
        if not associated or state == "DESCONOCIDO":
            reason = "DATOS_DISCREPANTES"
        elif external_payment and pay.proveedor_payment_id not in (None, external_payment):
            reason = "PAGO_ADICIONAL"
        elif pay.estado in {"RECHAZADO", "VENCIDO", "CANCELADO"} and state in {
            "REEMBOLSO_PARCIAL", "EN_DISPUTA"
        }:
            reason = "REVISION_FINANCIERA"
        elif last and version <= last.replace(tzinfo=last.tzinfo or timezone.utc):
            reason = "EVENTO_ANTERIOR"
        elif state == "CONTRACARGO_REINTEGRADO":
            # El destino de los fondos se concilia con la liquidación del vendedor.
            reason = "REVISION_FINANCIERA"
            db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == pid).values(estado=state, actualizado=version))
        elif state == "APROBADO" and pay.estado != "APROBADO" and needs_review(db, sale.id):
            reason = "APROBACION_NO_APLICABLE"
        elif state == "APROBADO" and (pay.estado not in {"PENDIENTE", "EN_PROCESO","APROBADO"}
                or (pay.estado != "APROBADO" and (mobile["fase"] != "RECIBIDO"
                    or sale.sucursal_id != order.sucursal_id or sale.cliente_id != order.cliente_id
                    or order.estado != "PENDIENTE" or sale.estado != "PENDIENTE"
                    or not sale.vence_at or expired(sale.vence_at))
                    and not recoverable_reservation(db, order, sale, mobile, pay))):
            reason = "APROBACION_NO_APLICABLE"
        elif (row["estado"] in {"CONCILIACION", "CREANDO"} and pay.estado in {"RECHAZADO", "VENCIDO", "CANCELADO"}
              and state in {"RECHAZADO", "CANCELADO"} and order_data is not None
              and order_data.closed_without_charge()):
            # The local payment was already closed without charge (for example the reservation
            # expired) and the provider confirms its order ended with nothing paid. Only the
            # uncertain attempt is settled; order, sale, payment, inventory and tickets stay as
            # they are. The provider's own result remains recorded in eventos_mp.
            reason = "CERRADO_SIN_CARGO"
            if external_payment and pay.proveedor_payment_id is None:
                pay.proveedor_payment_id = external_payment
            db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == pid)
                       .values(estado=pay.estado, actualizado=version))
        elif row["estado"] in {"REEMBOLSADO","CONTRACARGO","CONTRACARGO_REINTEGRADO","REEMBOLSO_PARCIAL","EN_DISPUTA"} and state not in {
            "REEMBOLSADO","CONTRACARGO"}:
            reason = "TRANSICION_NO_APLICABLE"
        elif (pay.estado in {"APROBADO","REEMBOLSADO","RECHAZADO","CANCELADO","VENCIDO"}
              and state not in {"REEMBOLSADO","CONTRACARGO","REEMBOLSO_PARCIAL","EN_DISPUTA"}
              and state != pay.estado):
            reason = "TRANSICION_NO_APLICABLE"
        else:
            old = pay.estado
            reason = "APLICADO"
            if external_payment:
                pay.proveedor_payment_id = external_payment
            if state in {"REEMBOLSADO","CONTRACARGO","REEMBOLSO_PARCIAL","EN_DISPUTA"}:
                reason = "REVISION_FINANCIERA"
                pay.estado = "REEMBOLSADO" if state in {"REEMBOLSADO","CONTRACARGO"} else "EN_PROCESO"
            elif state == "APROBADO" and old != "APROBADO":
                previous_sale, previous_order = sale.estado, order.estado
                sale.estado, sale.vence_at = "CONFIRMADA", None
                order.estado, pay.estado, pay.paid_at = "CONFIRMADO", state, utcnow()
                ticket(db, sale)
                db.execute(update(dispatch).where(dispatch.c.pedido_id == order.id).values(fase="CONFIRMADO"))
                event(db, None, order.id, mobile["fase"], "CONFIRMADO", "Pago verificado")
                record(db, "VENTA", sale, None, previous_sale)
                record(db, "PEDIDO", order, None, previous_order)
            else:
                pay.estado = "EN_PROCESO" if state == "AUTORIZADO" else state
            db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == pid).values(estado=state, actualizado=version))
            if (row["producto"] == "CHECKOUT_API" and order_data and order_data.status == "action_required"
                    and order_data.status_detail == "pending_challenge"):
                db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == pid).values(estado="CHALLENGE_PENDIENTE"))
            if old != pay.estado:
                record(db, "PAGO", pay, None, old, state)
        if reason == "APROBACION_NO_APLICABLE" and not db.scalar(select(Payment.id).where(
                Payment.venta_id == sale.id, Payment.id != pid,
                Payment.estado.in_(["PENDIENTE", "EN_PROCESO", "APROBADO"])).limit(1)):
            if pay.estado in {"PENDIENTE", "EN_PROCESO", "CANCELADO", "VENCIDO", "RECHAZADO"}:
                old = pay.estado
                pay.estado, pay.paid_at, pay.proveedor_payment_id = "APROBADO", utcnow(), external_payment
                db.execute(update(mp_attempt).where(mp_attempt.c.pago_id == pid)
                           .values(estado=state, actualizado=version, checkout_url=None))
                record(db, "PAGO", pay, None, old, "Aprobación verificada pendiente de resolución comercial")
    db.execute(insert(mp_event).values(pago_externo=resource, version=version, estado=state,
                                      monto=remote.transaction_amount, moneda=remote.currency_id,
                                      reembolsado=remote.transaction_amount_refunded,
                                      pago_id=match.pago_id if match else None, resultado=reason))
