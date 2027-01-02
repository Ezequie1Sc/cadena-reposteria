"""Geocodificación mexicana para el editor de sucursales."""
from collections import OrderedDict, deque
import re
from unicodedata import normalize as unicode_normalize
from threading import Lock
from time import monotonic

import httpx
from fastapi import HTTPException
from pydantic import BaseModel

from app.core.config import settings


class Place(BaseModel):
    lat: float
    lon: float
    tipo: str
    nombre: str | None
    calle: str | None
    numero_exterior: str | None
    colonia: str | None
    localidad: str | None
    municipio: str | None
    estado: str | None
    codigo_postal: str | None
    revisar_direccion: bool = False


def normalize(row: dict) -> Place | None:
    def field(*names):
        for key in names:
            raw = row.get(key)
            if isinstance(raw, str):
                value = " ".join(raw.split())
                if value and value.lower() != "unnamed road":
                    return value
        return None

    lat, lon = row.get("lat"), row.get("lon")
    if (field("country_code") or "").lower() != "mx":
        return None
    if not all(type(v) in (int, float) and -bound <= v <= bound
               for v, bound in ((lat, 90), (lon, 180))):
        return None
    kind = field("result_type") or "unknown"
    name = field("name")
    municipality = field("municipality", "county") or (name if kind == "county" else None)
    postal = field("postcode")
    return Place(
        lat=lat, lon=lon, tipo=kind, nombre=name,
        calle=field("street") or (name if kind == "street" else None),
        numero_exterior=field("housenumber"),
        colonia=field("suburb", "neighbourhood", "neighborhood", "district")
        or (name if kind in ("suburb", "district") else None),
        localidad=field("city", "town", "village", "locality") or (name if kind == "city" else None),
        municipio=re.sub(r"^municipio de ", "", municipality, flags=re.I) if municipality else None,
        estado=field("state") or (name if kind == "state" else None),
        codigo_postal=postal if postal and re.fullmatch(r"[0-9]{5}", postal) else None,
    )


def locality_key(value: str) -> str:
    return re.sub(r"[\u0300-\u0308]", "", unicode_normalize("NFD", value.casefold().strip()))


def select_results(rows: list[dict], params: dict) -> list[Place]:
    candidates = []
    for row in rows[:int(params["limit"])]:
        place = normalize(row)
        if place is not None:
            distance = row.get("distance")
            if type(distance) not in (float, int) or not 0 <= distance < float("inf"):
                distance = float("inf")
            candidates.append((distance, place))
    if "text" in params:
        # La misma calle puede existir en la cabecera y en otras localidades del municipio.
        parts = {locality_key(part) for part in params["text"].split(",") if part.strip()}
        places = [place for _, place in candidates]
        return sorted(places, key=lambda p: locality_key(p.localidad or "") not in parts)
    if not candidates:
        return []
    distance, nearest = min(candidates, key=lambda item: item[0])
    # Nunca mezclar componentes de distintos inmuebles.
    nearby = [p for d, p in candidates if d <= 30]
    if distance <= 30 and any(
        len({v for p in nearby if (v := getattr(p, field))}) > 1
        for field in ("codigo_postal", "numero_exterior", "calle")
    ):
        nearest.revisar_direccion = True
    return [nearest]


# El transporte omite el log INFO de Client.send que incluiría la URL con apiKey.
# Pool síncrono compartido por los threads del proceso.
_transport = httpx.HTTPTransport(retries=0, trust_env=False)
_cache = OrderedDict()
_windows = OrderedDict()
_lock = Lock()


def check_limits(user_id: int, host: str, now: float):
    for key, maximum in ((("user", user_id), 30), (("ip", host), 120)):
        hits = _windows.setdefault(key, deque())
        _windows.move_to_end(key)
        if len(_windows) > 4096:
            _windows.popitem(last=False)
        while hits and hits[0] <= now - 60:
            hits.popleft()
        if len(hits) >= maximum:
            raise HTTPException(429, "Demasiadas consultas", headers={"Retry-After": "60"})
        hits.append(now)


def lookup(user_id: int, host: str, operation: str, params: dict) -> list[Place]:
    secret = settings.geoapify_api_key
    key = secret.get_secret_value().strip() if secret else ""
    if not key:
        raise HTTPException(503, "Geocodificación no configurada")
    cache_key = (operation, tuple(params.items()))
    with _lock:
        now = monotonic()
        check_limits(user_id, host, now)
        while _cache and next(iter(_cache.values()))[0] <= now:
            _cache.popitem(last=False)
        if cache_key in _cache:
            return _cache[cache_key][1]

    places = fetch_places(operation, params, key)
    if operation == "autocomplete" and places:
        # Algunos índices distinguen acentos. Probar una sola variante devuelta
        # por el proveedor si solo encontró otras localidades del municipio.
        parts = params["text"].split(",")
        localities = {locality_key(p.localidad) for p in places if p.localidad}
        municipalities = {locality_key(p.municipio): p.municipio for p in places if p.municipio}
        for index, part in enumerate(parts[1:], 1):
            token = locality_key(part)
            spelling = municipalities.get(token)
            if spelling and token not in localities and spelling.casefold() != part.strip().casefold():
                parts[index] = " " + spelling
                try:
                    more = fetch_places(operation, {**params, "text": ",".join(parts)}, key)
                except HTTPException:
                    break  # Conservar la respuesta original si falla la ampliación.
                matches = [p for p in more if p.localidad and locality_key(p.localidad) == token]
                places = (matches + places)[:int(params["limit"])]
                break
    if places:
        with _lock:
            _cache[cache_key] = (monotonic() + 3600, places)
            _cache.move_to_end(cache_key)
            if len(_cache) > 512:
                _cache.popitem(last=False)
    return places


def fetch_places(operation: str, params: dict, key: str) -> list[Place]:
    request = httpx.Request(
        "GET", f"https://api.geoapify.com/v1/geocode/{operation}",
        params={**params, "apiKey": key, "lang": "es", "format": "json"},
        extensions={"timeout": httpx.Timeout(5).as_dict()},
    )
    try:
        response = _transport.handle_request(request)
        try:
            if response.status_code == 429:
                raise HTTPException(429, "Límite de consultas alcanzado")
            if response.status_code != 200:
                raise HTTPException(502, "Servicio de direcciones no disponible")
            response.read()
            body = response.json()
        finally:
            response.close()
    except httpx.TimeoutException:
        raise HTTPException(504, "Tiempo de consulta agotado") from None
    except (httpx.HTTPError, ValueError, UnicodeError):
        raise HTTPException(502, "Respuesta de direcciones inválida") from None
    rows = body.get("results") if isinstance(body, dict) else None
    if not isinstance(rows, list) or not all(isinstance(item, dict) for item in rows):
        raise HTTPException(502, "Respuesta de direcciones inválida")
    return select_results(rows, params)
