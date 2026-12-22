
"""Servicio de limitación de solicitudes de autenticación."""

import hashlib
import hmac
import ipaddress

from collections.abc import Callable
from contextlib import contextmanager
from dataclasses import dataclass
from typing import Iterator

from fastapi import HTTPException, Request, status
from sqlalchemy.orm import Session

from app.core.config import settings
from app.db.session import SessionLocal
from app.modules.auth.rate_limit_repository import (
    RateLimitResult,
    rate_limit_repository,
)


WINDOW_SECONDS = 60
EMAIL_IP_LIMIT = 5
IP_LIMIT = 30

REGISTRATION_WINDOW_SECONDS = 3600
REGISTRATION_IP_LIMIT = 5

SessionFactory = Callable[[], Session]


@dataclass(frozen=True)
class LoginRateLimitResult:
    """Resultado de evaluar los límites de autenticación."""

    allowed: bool
    retry_after: int = 0


def _client_ip(request: Request) -> str:
    """
    Obtiene la dirección IP desde la conexión.

    No confía directamente en X-Forwarded-For,
    porque el encabezado puede ser falsificado.
    """

    if request.client is None:
        return "unknown"

    host = request.client.host

    try:
        return str(ipaddress.ip_address(host))
    except ValueError:
        return host


def _rate_limit_key(
    *,
    category: str,
    identifier: str,
) -> str:
    """Genera una clave HMAC para proteger el identificador."""

    message = f"{category}:{identifier}".encode("utf-8")

    digest = hmac.new(
        settings.jwt_secret_key.encode("utf-8"),
        message,
        hashlib.sha256,
    ).hexdigest()

    return f"{category}:{digest}"


@contextmanager
def _rate_limit_session(
    session_factory: SessionFactory,
) -> Iterator[Session]:
    """Administra una sesión exclusiva para los contadores."""

    with session_factory() as db:
        yield db


def check_login_rate_limit(
    *,
    request: Request,
    email: str,
    session_factory: SessionFactory = SessionLocal,
) -> LoginRateLimitResult:
    """
    Contabiliza una solicitud de inicio de sesión.

    Utiliza contadores independientes para IP
    y para la combinación IP/correo.
    """

    ip = _client_ip(request)
    normalized_email = email.strip().lower()

    ip_key = _rate_limit_key(
        category="ip",
        identifier=ip,
    )

    email_ip_key = _rate_limit_key(
        category="email_ip",
        identifier=f"{ip}:{normalized_email}",
    )

    with _rate_limit_session(session_factory) as db:
        ip_result: RateLimitResult = (
            rate_limit_repository.record_attempt(
                db,
                key=ip_key,
                limit=IP_LIMIT,
                window_seconds=WINDOW_SECONDS,
            )
        )

        if not ip_result.allowed:
            return LoginRateLimitResult(
                allowed=False,
                retry_after=ip_result.retry_after,
            )

        email_result: RateLimitResult = (
            rate_limit_repository.record_attempt(
                db,
                key=email_ip_key,
                limit=EMAIL_IP_LIMIT,
                window_seconds=WINDOW_SECONDS,
            )
        )

        if not email_result.allowed:
            return LoginRateLimitResult(
                allowed=False,
                retry_after=email_result.retry_after,
            )

    return LoginRateLimitResult(allowed=True)


def enforce_login_rate_limit(
    *,
    request: Request,
    email: str,
    session_factory: SessionFactory = SessionLocal,
) -> None:
    """Rechaza solicitudes que superen los límites de login."""

    result = check_login_rate_limit(
        request=request,
        email=email,
        session_factory=session_factory,
    )

    if not result.allowed:
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail=(
                "Demasiados intentos de inicio de sesión. "
                "Intenta más tarde."
            ),
            headers={
                "Retry-After": str(result.retry_after),
            },
        )


def enforce_exchange_rate_limit(request: Request, category: str, session_factory: SessionFactory) -> None:
    key = _rate_limit_key(category=category, identifier=_client_ip(request))
    with _rate_limit_session(session_factory) as db:
        result = rate_limit_repository.record_attempt(db, key=key, limit=IP_LIMIT, window_seconds=WINDOW_SECONDS)
    if not result.allowed:
        raise HTTPException(429, "Demasiados intentos", headers={"Retry-After": str(result.retry_after)})


def check_registration_rate_limit(
    *,
    request: Request,
    session_factory: SessionFactory = SessionLocal,
) -> RateLimitResult:
    """
    Contabiliza una solicitud de registro por IP.

    Utiliza una categoría independiente de los
    contadores del inicio de sesión.

    El repositorio mantiene los contadores persistentes
    y utiliza operaciones atómicas en PostgreSQL.
    """

    ip = _client_ip(request)

    registration_key = _rate_limit_key(
        category="register_ip",
        identifier=ip,
    )

    with _rate_limit_session(session_factory) as db:
        return rate_limit_repository.record_attempt(
            db,
            key=registration_key,
            limit=REGISTRATION_IP_LIMIT,
            window_seconds=REGISTRATION_WINDOW_SECONDS,
        )


def enforce_registration_rate_limit(
    *,
    request: Request,
    session_factory: SessionFactory = SessionLocal,
) -> None:
    """Rechaza registros que superen el límite por IP."""

    result = check_registration_rate_limit(
        request=request,
        session_factory=session_factory,
    )

    if not result.allowed:
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail=(
                "Demasiadas solicitudes de registro. "
                "Intenta nuevamente más tarde."
            ),
            headers={
                "Retry-After": str(result.retry_after),
            },
        )


def enforce_credential_rate_limit(request: Request, identifier: str, action: str,
                                  session_factory: SessionFactory, *, sending: bool = False) -> None:
    """Ventanas independientes por operación, origen y cuenta, incluso entre varios workers."""
    keys = (("ip", _client_ip(request), IP_LIMIT),
            ("cuenta", identifier.strip().lower(), 3 if sending else EMAIL_IP_LIMIT * 2))
    with _rate_limit_session(session_factory) as db:
        for kind, value, limit in keys:
            result = rate_limit_repository.record_attempt(
                db, key=_rate_limit_key(category=f"{action}_{kind}", identifier=value),
                limit=limit, window_seconds=900 if sending else WINDOW_SECONDS,
            )
            if not result.allowed:
                raise HTTPException(429, "Demasiados intentos. Intenta más tarde.",
                                    headers={"Retry-After": str(result.retry_after)})
