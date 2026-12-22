from decimal import Decimal
from typing import Annotated, Literal

from pydantic import (
    ConfigDict,
    Field,
    StrictBool,
    computed_field,
    field_validator,
    model_validator,
)

from app.modules.orders.schemas import OrderCreate, OrderItemCreate
from app.shared.commerce import PositiveID, StrictModel

Money = Annotated[Decimal, Field(ge=0, max_digits=12, decimal_places=2)]


class RegisterCreate(StrictModel):
    sucursal_id: PositiveID
    nombre: str = Field(min_length=1, max_length=80)


class Open(StrictModel):
    caja_id: PositiveID
    fondo: Money


class Count(StrictModel):
    contado: Money


class Movement(StrictModel):
    tipo: Literal["INGRESO", "RETIRO"]
    importe: Money = Field(gt=0)
    motivo: str = Field(min_length=3, max_length=255)


class Lines(StrictModel):
    productos: list[OrderItemCreate] = Field(min_length=1, max_length=100)
    _unique = field_validator("productos")(
        OrderCreate.validate_unique_products.__func__
    )


class Basket(Lines):
    cliente_id: PositiveID | None = None


class Checkout(StrictModel):
    model_config = ConfigDict(
        json_schema_extra={
            "examples": [
                {
                    "sesion_id": 1,
                    "compra": {"productos": [{"producto_id": 1, "cantidad": 2}]},
                    "metodo": "EFECTIVO",
                    "efectivo_recibido": "500.00",
                },
                {
                    "sesion_id": 1,
                    "carrito_id": 2,
                    "metodo": "TARJETA",
                    "referencia": "TERM-00123",
                    "verificado": True,
                },
                {
                    "sesion_id": 1,
                    "compra": {"productos": [{"producto_id": 1, "cantidad": 1}]},
                    "metodo": "SPEI",
                    "referencia": "RASTREO-00123",
                    "verificado": True,
                },
            ]
        }
    )
    sesion_id: PositiveID
    carrito_id: PositiveID | None = None
    compra: Basket | None = None
    edicion: Basket | None = None
    total_esperado: Money | None = None
    metodo: Literal["EFECTIVO", "TARJETA", "SPEI"]
    efectivo_recibido: Money | None = None
    referencia: str | None = Field(None, min_length=3, max_length=255)
    verificado: StrictBool = False

    @model_validator(mode="after")
    def consistent(self):
        if (self.carrito_id is None) == (self.compra is None):
            raise ValueError("Indica compra o carrito_id")
        if self.edicion and (not self.carrito_id or self.total_esperado is None):
            raise ValueError("Editar requiere carrito_id y total_esperado")
        if self.metodo == "EFECTIVO":
            if self.efectivo_recibido is None or self.verificado or self.referencia:
                raise ValueError("En efectivo indica únicamente efectivo_recibido")
        elif (
            self.efectivo_recibido is not None
            or not self.referencia
            or not self.verificado
        ):
            raise ValueError("Verifica el cobro externo e indica su referencia")
        return self


class Refund(Lines):
    sesion_id: PositiveID
    motivo: str = Field(min_length=3, max_length=255)
    referencia: str | None = Field(None, min_length=3, max_length=255)


from datetime import datetime

from pydantic import BaseModel


class RegisterOut(RegisterCreate):
    id: int


class ShiftOut(BaseModel):
    id: int
    caja_id: int
    empleado_id: int
    fondo: Decimal
    apertura: datetime
    cierre: datetime | None
    contado: Decimal | None
    esperado_cierre: Decimal | None

    @computed_field
    @property
    def estado(self) -> Literal["ABIERTA", "CERRADA"]:
        return "CERRADA" if self.cierre else "ABIERTA"


class ShiftHistory(ShiftOut):
    sucursal_id: int


class Balance(BaseModel):
    sesion_id: int
    esperado: Decimal


class TillBalance(Balance):
    fondo: Decimal


class Closing(Balance):
    contado: Decimal
    diferencia: Decimal


class MovementOut(BaseModel):
    id: int
    usuario_id: int
    sesion_id: int
    tipo: str
    importe: Decimal
    motivo: str | None
    venta_id: int | None
    fecha: datetime


class CartOut(BaseModel):
    id: int
    sesion_id: int
    contenido: Basket
    creacion: datetime
    estado: str


class RefundOut(BaseModel):
    id: int
    venta_id: int
    sesion_id: int
    usuario_id: int
    fecha: datetime
    motivo: str
    importe: Decimal
    referencia: str | None


class CategoryOut(BaseModel):
    id: int
    nombre: str


class CatalogItem(CategoryOut):
    precio: Decimal
    sku: str
    codigo_barras: str | None
    categoria_id: int
    cantidad: int


class PosCustomer(BaseModel):
    id: int
    nombre: str


class CartDetail(CartOut):
    cliente: PosCustomer | None
    catalogo: list[CatalogItem]


class Assignment(BaseModel):
    sucursal_id: int
    producto_id: int
    asignado: bool


class Discarded(BaseModel):
    estado: Literal["DESCARTADO"]


class SessionSales(BaseModel):
    cobros: int
    ventas_brutas: Decimal
    devoluciones: Decimal
    ventas_netas: Decimal
