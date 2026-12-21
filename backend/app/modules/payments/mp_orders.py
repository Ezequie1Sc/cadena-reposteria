"""Contratos de Orders para el checkout alojado en México."""
from datetime import timedelta, timezone
import logging
import re
from decimal import Decimal
from typing import Annotated
from uuid import uuid4

from fastapi import HTTPException
from pydantic import AwareDatetime, BaseModel, Field, ValidationError, field_validator

from app.core.config import settings
from app.shared.commerce import utcnow
from . import mercado_pago as api


Money = Annotated[Decimal, Field(ge=0, max_digits=12, decimal_places=2)]
ORDER_ID = re.compile(r"ORD[A-Z0-9]{1,61}")
logger = logging.getLogger(__name__)


def creation_fields(ref, oid, amount, due, *, profile, payer_email):
    remaining = int((due.replace(tzinfo=due.tzinfo or timezone.utc) - utcnow()).total_seconds())
    if remaining < 1:
        raise HTTPException(409, "Reserva vencida")
    total = format(amount, ".2f")
    payload = {
        "type": "online", "processing_mode": "manual", "external_reference": ref,
        "total_amount": total, "expiration_time": f"PT{remaining}S",
        # Checkout Pro vía Orders: payer.email es obligatorio en toda order (documentación oficial).
        "payer": {"email": payer_email},
        "items": [{"title": f"Pedido {oid}", "unit_price": total, "quantity": 1}],
        "config": {"online": {
            "success_url": profile.success_url,
            "pending_url": profile.pending_url,
            "failure_url": profile.failure_url,
            "auto_return": "approved",
        }},
        "contexto": profile.financial_context,
    }
    return {"clave_orden": str(uuid4()), "solicitud_orden": payload}


class Transaction(BaseModel):
    id: str = Field(min_length=1, max_length=64)
    amount: Money
    paid_amount: Money = Decimal(0)
    status: str
    status_detail: str

    @field_validator("paid_amount", mode="before")
    @classmethod
    def _unpaid(cls, value):
        # Mercado Pago sends "paid_amount": null for failed payments: nothing was paid.
        return Decimal(0) if value is None else value


class Refund(BaseModel):
    id: str
    transaction_id: str
    amount: Money
    status: str


class Transactions(BaseModel):
    payments: list[Transaction] = Field(default_factory=list)
    refunds: list[Refund] = Field(default_factory=list)
    chargebacks: list[dict] = Field(default_factory=list)


class OrderSnapshot(BaseModel):
    id: str = Field(pattern=r"^ORD[A-Z0-9]{1,61}$")
    type: str
    processing_mode: str
    external_reference: str | None = None
    total_amount: Money
    total_paid_amount: Money
    user_id: int
    currency: str = Field(min_length=3, max_length=3)
    country_code: str
    integration_data: dict
    status: str
    status_detail: str
    last_updated_date: AwareDatetime
    transactions: Transactions = Field(default_factory=Transactions)

    def merchant_matches(self, profile):
        return self.processing_mode == "manual" and self._merchant_identity(profile)

    def native_merchant_matches(self, profile):
        return self.processing_mode == "automatic" and self._merchant_identity(profile)

    def _merchant_identity(self, profile):
        return (self.type == "online" and self.country_code == "MEX" and self.currency == "MXN"
                and self.user_id == profile.collector_id
                and str(self.integration_data.get("application_id")) == str(profile.application_id))

    def payment_state(self):
        payments = self.transactions.payments
        if len(payments) > 1:
            return "DESCONOCIDO"
        payment = payments[0] if payments else None
        if self.status == "charged_back" or self.transactions.chargebacks:
            stages = {item.get("status") for item in self.transactions.chargebacks}
            if self.status_detail == "in_process" or "in_process" in stages:
                return "EN_DISPUTA"
            if self.status_detail == "reimbursed" or "reimbursed" in stages:
                return "CONTRACARGO_REINTEGRADO"
            if self.status_detail == "settled" or "settled" in stages:
                return "CONTRACARGO"
            return "DESCONOCIDO"
        if self.status == "refunded" and self.status_detail == "refunded":
            return "REEMBOLSADO"
        if self.status == "processed":
            if not payment or payment.amount != self.total_amount:
                return "DESCONOCIDO"
            if self.status_detail == "partially_refunded" and 0 < self.refunded() < self.total_amount:
                return "REEMBOLSO_PARCIAL"
            if (self.status_detail == payment.status_detail == "accredited" and payment.status == "processed"
                    and self.total_paid_amount == payment.paid_amount == self.total_amount
                    and not self.transactions.refunds):
                return "APROBADO"
            return "DESCONOCIDO"
        if self.status == "action_required":
            return "AUTORIZADO" if self.status_detail == "waiting_capture" else "PENDIENTE"
        if self.status in {"failed", "canceled"} and (self.total_paid_amount or (payment and payment.paid_amount)):
            return "DESCONOCIDO"
        return {"created": "PENDIENTE", "processing": "EN_PROCESO", "failed": "RECHAZADO",
                "canceled": "CANCELADO"}.get(self.status, "DESCONOCIDO")

    def refunded(self):
        return sum((r.amount for r in self.transactions.refunds if r.status == "processed"), Decimal(0))

    def closed_without_charge(self):
        """Evidencia del proveedor de que la order terminó sin cobro."""
        if any(p.paid_amount for p in self.transactions.payments):
            return False
        if self.total_paid_amount is None:
            # Sin total_paid_amount solo cuenta como evidencia una order sin transacciones de pago.
            return not self.transactions.payments
        return self.total_paid_amount == 0


class HostedOrderSnapshot(OrderSnapshot):
    """Order de Checkout Pro vía Orders API, según la consulta detallada GET /v1/orders/{id}.

    Mercado Pago omite total_paid_amount en las orders de Checkout Pro que aún no registran
    cobros (verificado en Sandbox). Su ausencia no prueba que no hubo cargo: payment_state no
    aprueba sin ese importe y closed_without_charge exige además cero transacciones.
    Los demás campos siguen siendo obligatorios, como en Checkout API.
    """

    total_paid_amount: Money | None = None


def parse(data, *, product="CHECKOUT_API", operation="consulta"):
    model = HostedOrderSnapshot if product == "CHECKOUT_PRO" else OrderSnapshot
    try:
        return model.model_validate(data)
    except ValidationError as exc:
        fields = sorted({".".join(map(str, e["loc"])) or "respuesta"
                         for e in exc.errors(include_input=False, include_url=False)})
        logger.warning("event=order_validation result=rejected product=%s operation=%s fields=%s",
                       product, operation, ",".join(fields))
        raise HTTPException(503, "Respuesta de Orders incompleta") from None


def _identity_mismatches(order, row, profile, native, known):
    """Nombres de los controles de identidad que fallan; solo para el registro de diagnóstico."""
    checks = {
        "id": not known or order.id == known,
        "type": order.type == "online",
        "processing_mode": order.processing_mode == ("automatic" if native else "manual"),
        "country_code": order.country_code == "MEX",
        "currency": order.currency == "MXN",
        "user_id": order.user_id == profile.collector_id,
        "integration_data.application_id":
            str(order.integration_data.get("application_id")) == str(profile.application_id),
        "external_reference": order.external_reference == row["referencia"],
        "total_amount": order.total_amount == Decimal(row["solicitud_orden"]["total_amount"]),
    }
    return [name for name, ok in checks.items() if not ok]


def _needs_detail(data):
    """La respuesta de creación de Checkout Pro no basta si no cumple el contrato o no trae checkout_url."""
    if not isinstance(data, dict) or not data.get("checkout_url"):
        return True
    try:
        HostedOrderSnapshot.model_validate(data)
    except ValidationError:
        return True
    return False


def obtain(row, *, first_send, created_at, profile):
    native = row.get("producto") == "CHECKOUT_API"
    if native and first_send:
        raise HTTPException(409, "El diario nativo solo permite consultas")
    product = "CHECKOUT_API" if native else "CHECKOUT_PRO"
    known = row["orden_externa"]
    if not known and not first_send:
        start = created_at.replace(tzinfo=created_at.tzinfo or timezone.utc) - timedelta(minutes=5)
        end = min(utcnow(), start + timedelta(days=30))
        result = api.request("GET", "/v1/orders", params={
            "external_reference": row["referencia"], "begin_date": start.isoformat(),
            "end_date": end.isoformat(), "limit": 2,
        }, profile=profile)
        items = result.get("data")
        paging = result.get("paging")
        if (not isinstance(items, list) or len(items) != 1 or not isinstance(paging, dict)
                or str(paging.get("total")) != "1" or not isinstance(items[0], dict)
                or items[0].get("external_reference") != row["referencia"]
                or not ORDER_ID.fullmatch(str(items[0].get("id", "")))):
            raise HTTPException(503, "Order pendiente de conciliación")
        known = items[0]["id"]
    operation = "consulta"
    if known:
        data = api.request("GET", "/v1/orders/" + known, profile=profile)
    else:
        order_payload = {k: v for k, v in row["solicitud_orden"].items() if k != "contexto"}
        data = api.request("POST", "/v1/orders", json=order_payload, idempotency_key=row["clave_orden"], profile=profile)
        operation = "creacion"
        if not native and _needs_detail(data):
            # La order ya existe en Mercado Pago: se lee su versión detallada, nunca se crea otra.
            created = data.get("id") if isinstance(data, dict) else None
            if not isinstance(created, str) or not ORDER_ID.fullmatch(created):
                logger.warning("event=order_validation result=rejected product=%s operation=%s fields=id",
                               product, operation)
                raise HTTPException(503, "Respuesta de Orders incompleta")
            known = created
            data = api.request("GET", "/v1/orders/" + known, profile=profile)
            operation = "consulta_tras_creacion"
    order = parse(data, product=product, operation=operation)
    merchant_ok = order.native_merchant_matches(profile) if native else order.merchant_matches(profile)
    if ((known and order.id != known) or not merchant_ok or order.external_reference != row["referencia"]
            or order.total_amount != Decimal(row["solicitud_orden"]["total_amount"])):
        logger.warning("event=order_validation result=identity_mismatch product=%s operation=%s fields=%s",
                       product, operation, ",".join(_identity_mismatches(order, row, profile, native, known)))
        raise HTTPException(503, "Order no verificable")
    return order, data
