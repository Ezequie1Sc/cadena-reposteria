from datetime import datetime
from decimal import Decimal
from app.shared.commerce import ORMModel
from app.modules.sales.schemas import SaleResponse
from app.modules.payments.schemas import PaymentResponse


class TicketResponse(ORMModel):
    id: int
    numero_ticket: str
    fecha_emision: datetime
    venta: SaleResponse
    sucursal_nombre: str
    pagos: list[PaymentResponse]
    metodos: dict[int, str]
    comercio: str | None = None
    empleado: str | None = None
    efectivo_recibido: Decimal | None = None
    cambio: Decimal | None = None
    sesion_id: int | None = None
    modalidad: str | None = None
    costo_envio: Decimal | None = None
    devolucion_acumulada: Decimal = Decimal("0.00")
    pagado: bool
    impuestos_desglosados: Decimal | None = None
    aviso: str = "Comprobante comercial. No es CFDI. Impuestos no desglosados."
