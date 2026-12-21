"""Contratos de Orders para el checkout alojado en México."""
from datetime import timedelta, timezone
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


def parse(data):
    try:
        return OrderSnapshot.model_validate(data)
    except ValidationError:
        raise HTTPException(503, "Respuesta de Orders incompleta") from None


def obtain(row, *, first_send, created_at, profile):
    native = row.get("producto") == "CHECKOUT_API"
    if native and first_send:
        raise HTTPException(409, "El diario nativo solo permite consultas")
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
                or not re.fullmatch(r"ORD[A-Z0-9]{1,61}", str(items[0].get("id", "")))):
            raise HTTPException(503, "Order pendiente de conciliación")
        known = items[0]["id"]
    if known:
        data = api.request("GET", "/v1/orders/" + known, profile=profile)
    else:
        order_payload = {k: v for k, v in row["solicitud_orden"].items() if k != "contexto"}
        data = api.request("POST", "/v1/orders", json=order_payload, idempotency_key=row["clave_orden"], profile=profile)
    order = parse(data)
    merchant_ok = order.native_merchant_matches(profile) if native else order.merchant_matches(profile)
    if ((known and order.id != known) or not merchant_ok or order.external_reference != row["referencia"]
            or order.total_amount != Decimal(row["solicitud_orden"]["total_amount"])):
        raise HTTPException(503, "Order no verificable")
    return order, data
