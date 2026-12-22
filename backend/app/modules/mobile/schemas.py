from datetime import time
from decimal import Decimal
from typing import Annotated, Literal
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError
from pydantic import Field, model_validator
from app.shared.commerce import StrictModel, PositiveID
from app.modules.pos.schemas import Lines, Money

Label = Annotated[str, Field(min_length=1, max_length=120)]
Km = Annotated[Decimal, Field(ge=0, max_digits=10, decimal_places=3)]


class Address(StrictModel):
    alias: Label
    destinatario: Label
    telefono: str = Field(pattern=r"^\+?[0-9 ()-]{7,20}$")
    calle: Label
    exterior: Label
    interior: Label | None = None
    colonia: Label
    municipio: Label
    estado: Label
    codigo_postal: str = Field(pattern=r"^[0-9]{5}$")
    referencias: str | None = Field(None, max_length=500)
    latitud: Decimal = Field(ge=-90, le=90, max_digits=10, decimal_places=7)
    longitud: Decimal = Field(ge=-180, le=180, max_digits=10, decimal_places=7)
    predeterminada: bool = False


class Band(StrictModel):
    desde: Km
    hasta: Km
    tarifa: Money


class Window(StrictModel):
    dia: int = Field(ge=0, le=6)
    inicio: time
    fin: time

    @model_validator(mode="after")
    def valid(self):
        if self.inicio.tzinfo or self.fin.tzinfo or self.inicio >= self.fin:
            raise ValueError("Horario local inválido")
        return self


class Policy(StrictModel):
    habilitada: bool = False
    max_km: Km | None = None
    zona_horaria: str = "America/Merida"
    horarios: list[Window] = Field(default_factory=list, max_length=100)
    tarifas: list[Band] = Field(default_factory=list, max_length=100)
    minimo: Money | None = None
    gratis_desde: Money | None = None
    contra_entrega: bool = False

    @model_validator(mode="after")
    def valid(self):
        try:
            ZoneInfo(self.zona_horaria)
        except (ZoneInfoNotFoundError, ValueError):
            raise ValueError("Zona horaria inválida")
        end = Decimal(0)
        for b in self.tarifas:
            if b.desde != end or b.hasta <= end:
                raise ValueError("Tarifas contiguas desde cero, sin superposición")
            end = b.hasta
        if self.tarifas and self.max_km != end:
            raise ValueError("El último límite debe coincidir con la cobertura")
        if self.habilitada and (not self.horarios or not self.tarifas):
            raise ValueError("Configura tarifas y horarios")
        return self


class QuoteRequest(Lines):
    modalidad: Literal["RECOGIDA", "DOMICILIO"]
    sucursal_id: PositiveID | None = None
    domicilio_id: PositiveID | None = None
    metodo: Literal["SPEI", "CONTRA_ENTREGA", "MERCADO_PAGO"] = "SPEI"

    @model_validator(mode="after")
    def valid(self):
        if self.modalidad == "RECOGIDA" and (
            not self.sucursal_id or self.domicilio_id or self.metodo == "CONTRA_ENTREGA"
        ):
            raise ValueError("Recogida requiere sucursal y pago electrónico")
        if self.modalidad == "DOMICILIO" and not self.domicilio_id:
            raise ValueError("Indica domicilio para elegir sucursal")
        return self


class Confirm(StrictModel):
    cotizacion_id: PositiveID


class Assignment(StrictModel):
    empleado_id: PositiveID


class Transition(StrictModel):
    estado: Literal[
        "CONFIRMADO",
        "PREPARANDO",
        "LISTO_PARA_RECOGER",
        "LISTO_PARA_ENVIO",
        "EN_CAMINO",
        "ENTREGADO",
        "ENTREGA_FALLIDA",
        "CANCELADO",
    ]
    motivo: str | None = Field(None, min_length=3, max_length=250)
    efectivo_recibido: Money | None = None


class Reconciliation(StrictModel):
    referencia: Label


from datetime import datetime
from pydantic import BaseModel


class AddressRow(BaseModel):
    id: int
    cliente_id: int
    datos: dict[str, str | None]
    predeterminada: bool


class PricedLine(BaseModel):
    producto_id: int
    nombre: str
    cantidad: int
    existencias: int
    precio_unitario: Decimal
    importe: Decimal


class Offer(BaseModel):
    productos: list[PricedLine]
    sucursal_id: int
    modalidad: Literal["RECOGIDA", "DOMICILIO"]
    metodo: Literal["SPEI", "CONTRA_ENTREGA", "MERCADO_PAGO"]
    subtotal: Decimal
    descuento: Decimal
    envio: Decimal
    total: Decimal
    distancia_km: Decimal | None
    domicilio: dict[str, str | None] | None
    origen: list[str] | None
    tarifa_aplicada: Band | None


class Quotation(Offer):
    cotizacion_id: int
    vence: datetime


class OrderId(BaseModel):
    pedido_id: int


class DeliveryEvent(BaseModel):
    estado: str
    created_at: datetime


class OrderBilling(StrictModel):
    venta_id: PositiveID
    cliente_id: PositiveID
    estado: Literal["PENDIENTE", "EMITIDA", "CANCELADA"] | None


class Tracking(Offer):
    facturacion: OrderBilling | None = None
    pedido_id: int
    folio: str
    estado: str
    estado_pago: str
    ticket_id: int | None
    historial: list[DeliveryEvent]
    cambio: Decimal | None


class Assigned(OrderId):
    repartidor_id: int


class StateResult(BaseModel):
    estado: str
    cambio: Decimal | None = None


class Settlement(BaseModel):
    conciliado: bool
    importe: Decimal


class Channel(BaseModel):
    productos: Decimal
    envios: Decimal
    devoluciones: Decimal
    neto: Decimal


class ProductAvailable(BaseModel):
    id: int
    nombre: str
    sku: str
    precio: Decimal
    imagen_url: str | None
    cantidad: int
