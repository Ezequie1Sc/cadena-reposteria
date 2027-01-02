from typing import Annotated

from fastapi import APIRouter, HTTPException, Query, Request, Response

from app.core.permissions import AdminUser
from .service import Place, lookup

router = APIRouter(prefix="/geocoding", tags=["Geocodificación"])


def resolve(request: Request, response: Response, user_id: int, operation: str, **params):
    response.headers["Cache-Control"] = "private, no-store"
    host = request.client.host if request.client else "unknown"
    return lookup(user_id, host, operation, params)


@router.get("/autocomplete")
def autocomplete(request: Request, response: Response, actor: AdminUser,
                 q: Annotated[str, Query(min_length=3, max_length=200)]) -> list[Place]:
    text = " ".join(q.split())
    if len(text) < 3:
        raise HTTPException(422, "Escribe al menos tres caracteres")
    return resolve(request, response, actor.id, "autocomplete", text=text,
                   filter="countrycode:mx", bias="countrycode:mx", limit="6")


@router.get("/reverse")
def reverse(request: Request, response: Response, actor: AdminUser,
            lat: Annotated[float, Query(ge=-90, le=90)],
            lon: Annotated[float, Query(ge=-180, le=180)]) -> list[Place]:
    return resolve(request, response, actor.id, "reverse", lat=f"{lat:.5f}",
                   lon=f"{lon:.5f}", limit="4")
