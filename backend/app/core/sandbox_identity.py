"""Guard de identidad Sandbox de Mercado Pago para los ambientes no comerciales.

Staging es el ambiente de demostración: solo puede crear operaciones con identidades Sandbox
verificadas. La política es fail-closed: cualquier duda impide crear la operación.

1. Identidad fijada en código. El par (vendedor, aplicación) del perfil debe estar en
   AUTHORIZED para su producto, y el ambiente financiero debe ser "test". Solo un commit
   revisado amplía la lista; ninguna variable de entorno puede hacerlo.
2. Identidad efectiva de la credencial. GET /users/me (recurso usado por el SDK oficial de
   Mercado Pago) debe devolver como titular del token el mismo vendedor fijado. Así se
   detecta un token de otra cuenta, aunque las variables de ID estén bien escritas.
3. La aplicación se confirma en cada respuesta del proveedor: integration_data.application_id
   de las órdenes y client_id de las preferencias. Ninguno de los dos se acepta si no
   coincide con el perfil.

Producción (APP_ENV=production) no pasa por este guard y conserva sus protecciones.
"""

import hashlib
import logging
import threading
import time

import httpx
from fastapi import HTTPException

logger = logging.getLogger(__name__)

# Pares (vendedor, aplicación) Sandbox verificados. Para ampliarlos hace falta revisión de código.
AUTHORIZED: dict[str, frozenset[tuple[int, int]]] = {
    # Vendedor de prueba y aplicación nativa validados en la homologación de Checkout API (V3.6.x).
    "CHECKOUT_API": frozenset({(3901701453, 1207026765573677)}),
    # Mismo vendedor de prueba con la aplicación Checkout Pro del ambiente Prueba. Su token,
    # Application ID y secreto de webhook siguen siendo independientes de los de Checkout API.
    "CHECKOUT_PRO": frozenset({(3901701453, 1478166553089844)}),
}
GUARDED_ENVIRONMENTS = frozenset({"staging", "development"})
VERIFIED_TTL_SECONDS = 600
REJECTED = "Identidad Sandbox de Mercado Pago no verificada"

_client = httpx.Client(base_url="https://api.mercadopago.com", timeout=5)
_verified: dict[tuple, float] = {}
_lock = threading.Lock()


def required(cfg) -> bool:
    return cfg.app_env in GUARDED_ENVIRONMENTS


def authorized(profile) -> bool:
    """Comprobación local, sin red: identidad fijada y ambiente financiero de prueba."""
    return (
        profile is not None
        and profile.environment == "test"
        and (profile.collector_id, profile.application_id)
        in AUTHORIZED.get(profile.product, frozenset())
    )


def offered(cfg, profile) -> bool:
    """Indica si el producto puede anunciarse como disponible en el ambiente actual."""
    return not required(cfg) or authorized(profile)


def _fingerprint(profile) -> tuple:
    token = profile.access_token.get_secret_value()
    return (
        profile.product,
        profile.collector_id,
        profile.application_id,
        hashlib.sha256(token.encode()).hexdigest(),
    )


def account_owner(profile) -> int | None:
    """Titular efectivo del token, según Mercado Pago. None si no hay respuesta verificable."""
    try:
        response = _client.get(
            "/users/me",
            headers={"Authorization": f"Bearer {profile.access_token.get_secret_value()}"},
        )
        if response.status_code != 200:
            return None
        data = response.json()
    except (httpx.HTTPError, ValueError):
        return None
    owner = data.get("id") if isinstance(data, dict) else None
    if isinstance(owner, bool) or not isinstance(owner, int | str):
        return None
    try:
        return int(owner)
    except ValueError:
        return None


def _reject(profile, reason):
    logger.warning(
        "event=sandbox_identity result=rejected product=%s reason=%s",
        getattr(profile, "product", "unknown"),
        reason,
    )
    raise HTTPException(503, REJECTED)


def verify(cfg, profile) -> None:
    """Exige identidad Sandbox verificada antes de crear operaciones. Fail-closed."""
    if not required(cfg):
        return
    if profile is None:
        _reject(profile, "missing_profile")
    if profile.environment != "test":
        _reject(profile, "commercial_environment")
    if not authorized(profile):
        _reject(profile, "unauthorized_identity")
    key = _fingerprint(profile)
    now = time.monotonic()
    with _lock:
        if _verified.get(key, 0) > now:
            return
    owner = account_owner(profile)
    if owner is None:
        _reject(profile, "provider_unverifiable")
    if owner != profile.collector_id:
        _reject(profile, "seller_mismatch")
    with _lock:
        _verified[key] = now + VERIFIED_TTL_SECONDS
    logger.info("event=sandbox_identity result=verified product=%s", profile.product)


def application_confirmed(cfg, profile, application_id) -> bool:
    """Confirma la aplicación que Mercado Pago informa en su respuesta (client_id o application_id)."""
    if not required(cfg):
        return True
    return application_id is not None and str(application_id) == str(profile.application_id)


def reset() -> None:
    with _lock:
        _verified.clear()
