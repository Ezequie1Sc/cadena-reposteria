from decimal import Decimal, InvalidOperation
from typing import Protocol
import httpx
from fastapi import HTTPException
from app.core.config import settings


class RoadProvider(Protocol):
    def kilometres(self, origin, destination, timeout: float) -> Decimal | None: ...


class OSRM:
    def __init__(self, client=None):
        self.client = client

    def kilometres(self, origin, destination, timeout):
        if not settings.osrm_base_url:
            raise HTTPException(
                503, "Enrutamiento no configurado. Selecciona recogida."
            )
        coordinates = f"{origin[1]},{origin[0]};{destination[1]},{destination[0]}"
        try:
            get = self.client.get if self.client else httpx.get
            r = get(
                settings.osrm_base_url.rstrip("/") + "/route/v1/driving/" + coordinates,
                params={"overview": "false", "steps": "false"},
                timeout=timeout,
                follow_redirects=False,
                **({} if self.client else {"trust_env": False}),
            )
            data = r.json()
            if data.get("code") in {"NoRoute", "NoSegment"}:
                return None
            r.raise_for_status()
            if data["code"] != "Ok":
                raise ValueError()
            km = Decimal(str(data["routes"][0]["distance"])) / 1000
            if not km.is_finite() or km < 0:
                raise ValueError()
            return km
        except (
            httpx.HTTPError,
            ValueError,
            KeyError,
            TypeError,
            IndexError,
            AttributeError,
            InvalidOperation,
        ):
            raise HTTPException(
                503, "Ruta por carretera no disponible. Selecciona recogida."
            ) from None


def get_provider():
    with httpx.Client(trust_env=False, follow_redirects=False) as client:
        yield OSRM(client)
