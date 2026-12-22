"""OAuth exclusivo del propietario. Ningún token de aquí habilita cobros."""
import base64
import hashlib
import json
import secrets
from datetime import datetime, timedelta, timezone
from urllib.parse import urlencode, urlsplit

import httpx
from cryptography.fernet import InvalidToken
from fastapi import APIRouter, HTTPException, Request, Response
from pydantic import BaseModel, ConfigDict, Field, SecretStr

from app.core.admin_auth import RecentAdmin
from app.core.auth import DbSession
from app.core.config import settings
from app.core.permissions import AdminUser
from app.modules.auth.audit import record_event
from .common import execute, row
from .mail import private_cipher

router = APIRouter(prefix="/administracion/mercado-pago", tags=["Mercado Pago OAuth"])
AUTH = "https://auth.mercadopago.com/authorization"
TOKEN = "https://api.mercadopago.com/oauth/token"
STATE_TTL = timedelta(minutes=10)
RETRY_DELAY = timedelta(seconds=3)
STALE = "La vinculación cambió. Actualiza el estado."


class Callback(BaseModel):
    model_config = ConfigDict(extra="forbid")
    state: str = Field(pattern=r"^[A-Za-z0-9_-]{43}$", repr=False)
    code: str | None = Field(None, min_length=1, max_length=2048, repr=False)


class Version(BaseModel):
    version: int = Field(ge=0)


class Seller(BaseModel):
    """Material privado de prevalidación, sin capacidad de crear pagos."""
    model_config = ConfigDict(frozen=True)
    collector_id: int
    application_id: int
    access_token: SecretStr = Field(repr=False, exclude=True)
    public_key: str | None = Field(default=None, repr=False, exclude=True)
    expires: datetime


def now():
    return datetime.now(timezone.utc)


def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


def owner(actor, response):
    response.headers["Cache-Control"] = "no-store"
    if settings.app_env not in {"staging", "test"} or settings.mercado_pago_environment != "test":
        raise HTTPException(404, "Vinculación de pruebas deshabilitada")
    if not settings.mp_oauth_owner_id:
        raise HTTPException(503, "Propietario sin configurar")
    if actor.id != settings.mp_oauth_owner_id:
        raise HTTPException(403, "Solo el propietario puede gestionar Mercado Pago")
    return actor.id


def vault():
    try:
        uri = urlsplit(settings.mp_oauth_redirect_uri or "")
        if (uri.scheme == "https" and uri.hostname and not uri.username and not uri.password
                and uri.path == "/mp-callback.html" and not uri.query and not uri.fragment
                and "https://" + uri.netloc in settings.cors_origins
                and settings.mp_oauth_client_id and settings.mp_oauth_client_secret
                and settings.mp_oauth_encryption_key):
            return private_cipher(settings.mp_oauth_encryption_key.get_secret_value())
    except ValueError:
        pass
    raise HTTPException(503, "Configuración OAuth incompleta")


def current(db, lock=False):
    return row(db, "SELECT * FROM gestion_interna.mp_oauth WHERE id=1" +
               (" FOR UPDATE" if lock else ""))


def status(link):
    linked = link["vendedor"] is not None
    try:
        vault()
        if linked and not link["renovando"]:
            read_tokens(link)
        ready = True
    except HTTPException:
        ready = False
    valid = linked and ready and not link["renovando"] and link["vence"] > now() and matches(link)
    return dict(configurado=ready, conectado=valid, ambiente="test", version=link["version"],
                vendedor=str(link["vendedor"]) if linked else None,
                vence=link["vence"], requiere_renovacion=bool(
                    linked and ready and matches(link) and not link["renovando"]
                    and link["vence"] <= now() + timedelta(days=7)))


def matches(link):
    return (link["propietario"] == settings.mp_oauth_owner_id
            and link["aplicacion"] == settings.mp_oauth_client_id)


@router.get("")
def get_status(actor: AdminUser, db: DbSession, response: Response):
    owner(actor, response)
    return status(current(db))


@router.post("/autorizar")
def authorize(actor: RecentAdmin, db: DbSession, request: Request, response: Response):
    uid = owner(actor, response)
    cipher = vault()
    link = current(db, True)
    if link["estado_hash"] and link["limite"] > now() + STATE_TTL - RETRY_DELAY:
        raise HTTPException(429, "Espera unos segundos para iniciar otra autorización",
                            headers={"Retry-After": "3"})
    if link["vendedor"]:
        raise HTTPException(409, "Desconecta primero la cuenta vinculada")
    state, verifier = secrets.token_urlsafe(32), secrets.token_urlsafe(64)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip("=")
    execute(db, """UPDATE gestion_interna.mp_oauth SET version=version+1,
        propietario=:uid, aplicacion=:app, estado_hash=:state, sesion_hash=:session,
        verificador=:pkce, limite=:deadline WHERE id=1""",
        uid=uid, app=settings.mp_oauth_client_id, state=digest(state), deadline=now()+STATE_TTL,
        session=digest(request.headers["authorization"]), pkce=cipher.encrypt(verifier.encode()))
    db.commit()
    params = dict(response_type="code", client_id=settings.mp_oauth_client_id, platform_id="mp",
                  redirect_uri=settings.mp_oauth_redirect_uri, state=state,
                  code_challenge=challenge, code_challenge_method="S256")
    return {"url": AUTH + "?" + urlencode(params)}


def exchange(grant, **data):
    try:
        result = httpx.post(TOKEN, json=dict(
            client_id=str(settings.mp_oauth_client_id),
            client_secret=settings.mp_oauth_client_secret.get_secret_value(),
            grant_type=grant, test_token="true", **data), timeout=8, follow_redirects=False)
        if result.status_code == 200:
            payload = result.json()
            if (isinstance(payload, dict) and payload.get("live_mode") is False
                    and type(payload.get("user_id")) is int and 0 < payload["user_id"] < 2**63
                    and type(payload.get("expires_in")) is int and 0 < payload["expires_in"] <= 31536000
                    and str(payload.get("token_type")).lower() == "bearer"
                    and all(isinstance(payload.get(k), str) and payload[k].strip()
                            for k in ("access_token", "refresh_token"))
                    and (not payload.get("public_key") or isinstance(payload["public_key"], str))):
                return payload
    except (httpx.HTTPError, ValueError):
        pass
    raise HTTPException(502, "Mercado Pago no confirmó la autorización de prueba")


def save(db, version, uid, data, action):
    # Nunca reactivar una autorización desconectada mientras se consultaba al proveedor.
    secret = vault().encrypt(json.dumps(dict(
        purpose="mp-oauth-test", seller=data["user_id"], app=settings.mp_oauth_client_id,
        access_token=data["access_token"], refresh_token=data["refresh_token"],
        public_key=data.get("public_key"))).encode())
    result = row(db, """UPDATE gestion_interna.mp_oauth SET version=version+1,
        vendedor=:seller, vence=:expiry, secreto=:secret, renovando=false
        WHERE id=1 AND version=:version AND propietario=:uid AND aplicacion=:app RETURNING *""",
        version=version, uid=uid, app=settings.mp_oauth_client_id, seller=data["user_id"],
        expiry=now()+timedelta(seconds=data["expires_in"]), secret=secret)
    if not result:
        raise HTTPException(409, STALE)
    record_event(db, uid, uid, action)
    db.commit()
    return result


@router.post("/callback")
def callback(data: Callback, actor: AdminUser, db: DbSession, request: Request, response: Response):
    uid = owner(actor, response)
    cipher = vault()
    link = current(db, True)
    if (not matches(link) or not link["estado_hash"] or link["limite"] <= now()
            or not secrets.compare_digest(link["estado_hash"], digest(data.state))
            or link["sesion_hash"] != digest(request.headers["authorization"])):
        raise HTTPException(400, "Autorización inválida o vencida")
    execute(db, """UPDATE gestion_interna.mp_oauth SET estado_hash=NULL, sesion_hash=NULL,
        verificador=NULL, limite=NULL, version=version+1 WHERE id=1""")
    db.commit()  # El estado queda consumido incluso si falla el intercambio.
    if not data.code:
        return status(current(db))
    try:
        verifier = cipher.decrypt(bytes(link["verificador"])).decode()
    except InvalidToken:
        raise HTTPException(503, "Vuelve a iniciar la vinculación") from None
    tokens = exchange("authorization_code", code=data.code, code_verifier=verifier,
                      redirect_uri=settings.mp_oauth_redirect_uri)
    return status(save(db, link["version"]+1, uid, tokens, "MP_VINCULADO"))


def read_tokens(link):
    if (settings.app_env not in {"staging", "test"} or settings.mercado_pago_environment != "test"
            or not matches(link) or not link["secreto"] or link["renovando"]):
        raise HTTPException(409, "Se requiere una nueva vinculación")
    try:
        data = json.loads(vault().decrypt(bytes(link["secreto"])))
        if (data["purpose"] == "mp-oauth-test" and data["seller"] == link["vendedor"]
                and data["app"] == link["aplicacion"]):
            return data
    except (InvalidToken, ValueError, KeyError):
        pass
    raise HTTPException(503, "Comprueba la clave de cifrado de la vinculación")


def refresh(db, uid, version):
    link = current(db, True)
    if link["version"] != version or not status(link)["requiere_renovacion"]:
        raise HTTPException(409, STALE)
    previous = read_tokens(link)["refresh_token"]
    # Un refresh token se usa una sola vez. Ante resultado incierto exigir nueva autorización.
    execute(db, "UPDATE gestion_interna.mp_oauth SET renovando=true, version=version+1 WHERE id=1")
    db.commit()
    data = exchange("refresh_token", refresh_token=previous)
    if data["user_id"] != link["vendedor"] or data["refresh_token"] == previous:
        raise HTTPException(502, "Renovación no verificable. Vuelve a vincular la cuenta")
    return save(db, version+1, uid, data, "MP_RENOVADO")


@router.post("/renovar")
def renew(data: Version, actor: RecentAdmin, db: DbSession, response: Response):
    return status(refresh(db, owner(actor, response), data.version))


@router.post("/desconectar")
def disconnect(data: Version, actor: RecentAdmin, db: DbSession, response: Response):
    uid = owner(actor, response)
    result = row(db, """UPDATE gestion_interna.mp_oauth SET version=version+1,
        propietario=NULL, aplicacion=NULL, vendedor=NULL, vence=NULL, secreto=NULL,
        estado_hash=NULL, sesion_hash=NULL, verificador=NULL, limite=NULL, renovando=false
        WHERE id=1 AND version=:version RETURNING *""", version=data.version)
    if not result:
        raise HTTPException(409, STALE)
    record_event(db, uid, uid, "MP_DESCONECTADO")
    db.commit()
    return status(result)


def resolve_seller(db, product: str) -> Seller:
    """Prevalidación interna con sesión exclusiva. Nunca reemplaza PaymentProfileRegistry."""
    if product == "CHECKOUT_API":
        raise HTTPException(409, "Checkout API Native sin homologación OAuth para Orders")
    if (settings.app_env not in {"test", "staging"} or settings.mercado_pago_environment != "test"
            or product != "CHECKOUT_PRO"):
        raise HTTPException(409, "Producto sin homologación OAuth")
    link = current(db)
    if status(link)["requiere_renovacion"]:
        link = refresh(db, settings.mp_oauth_owner_id, link["version"])
    tokens = read_tokens(link)
    if link["vence"] <= now():
        raise HTTPException(409, "Vinculación vencida")
    return Seller(collector_id=link["vendedor"], application_id=link["aplicacion"],
                  access_token=tokens["access_token"], public_key=tokens["public_key"],
                  expires=link["vence"])
