"""Perfiles financieros tipados e inmutables y registro centralizado para Mercado Pago."""
from typing import Literal
from urllib.parse import urlsplit

from fastapi import HTTPException
from pydantic import BaseModel, ConfigDict, Field, SecretStr

ProductType = Literal["CHECKOUT_PRO", "CHECKOUT_API"]
ChannelType = Literal["HOSTED_CHECKOUT", "MOBILE_NATIVE"]
EnvironmentType = Literal["test", "production"]
ProfileStatus = Literal["AUSENTE", "INCOMPLETO", "VALIDO", "INCOMPATIBLE"]


class PaymentProfile(BaseModel):
    """Perfil financiero inmutable para una operación de Mercado Pago."""

    model_config = ConfigDict(frozen=True)

    product: ProductType
    channel: ChannelType
    environment: EnvironmentType
    collector_id: int = Field(gt=0)
    application_id: int = Field(gt=0)
    access_token: SecretStr = Field(repr=False)
    public_key: str | None = None
    webhook_secret: SecretStr = Field(repr=False)
    notification_url: str | None = None
    success_url: str | None = None
    failure_url: str | None = None
    pending_url: str | None = None
    source: Literal["MP_PRO", "LEGACY_MERCADO_PAGO", "MP_NATIVE"]

    @property
    def financial_context(self) -> dict:
        return {
            "comercio": self.collector_id,
            "aplicacion": self.application_id,
            "ambiente": self.environment,
        }

    def matches_context(self, context: dict | None) -> bool:
        return isinstance(context, dict) and context == self.financial_context


class ProfileDiagnostic(BaseModel):
    """Diagnóstico seguro de disponibilidad de un perfil sin exponer secretos."""

    model_config = ConfigDict(frozen=True)

    product: ProductType
    status: ProfileStatus
    creation_enabled: bool
    reconciliation_available: bool
    reason: str | None = None


def _secret_value(value: SecretStr | str | None) -> str | None:
    if value is None:
        return None
    raw = value.get_secret_value() if isinstance(value, SecretStr) else str(value)
    return raw if raw else None


def _environment_for(cfg) -> EnvironmentType:
    if cfg.mercado_pago_environment:
        return cfg.mercado_pago_environment
    return "production" if cfg.app_env == "production" else "test"


def _valid_https_urls(cfg) -> bool:
    for url in (
        cfg.mercado_pago_notification_url,
        cfg.mercado_pago_success_url,
        cfg.mercado_pago_failure_url,
        cfg.mercado_pago_pending_url,
    ):
        parts = urlsplit(url or "")
        if (
            parts.scheme != "https"
            or not parts.hostname
            or parts.username
            or parts.password
            or parts.fragment
            or parts.query
        ):
            return False
    return True


def _pro_raw_fields(cfg) -> tuple[dict, Literal["MP_PRO", "LEGACY_MERCADO_PAGO"] | None, str | None]:
    explicit = {
        "access_token": _secret_value(cfg.mp_pro_access_token),
        "public_key": cfg.mp_pro_public_key or None,
        "application_id": cfg.mp_pro_application_id,
        "collector_id": cfg.mp_pro_collector_id,
        "webhook_secret": _secret_value(cfg.mp_pro_webhook_secret),
    }
    legacy = {
        "access_token": _secret_value(cfg.mercado_pago_access_token),
        "public_key": cfg.mercado_pago_public_key or None,
        "application_id": cfg.mercado_pago_application_id,
        "collector_id": cfg.mercado_pago_collector_id,
        "webhook_secret": _secret_value(cfg.mercado_pago_webhook_secret),
    }
    has_explicit = any(v is not None for v in explicit.values())
    has_legacy = any(v is not None for v in legacy.values())
    if has_explicit:
        # No mezclar parcialmente MP_PRO_* con variables históricas MERCADO_PAGO_*
        required_explicit = ("access_token", "application_id", "collector_id", "webhook_secret")
        if not all(explicit[k] is not None for k in required_explicit) and has_legacy:
            return explicit, "MP_PRO", "Mezcla ambigua entre perfil MP_PRO_* incompleto y variables históricas MERCADO_PAGO_*"
        return explicit, "MP_PRO", None
    if has_legacy:
        return legacy, "LEGACY_MERCADO_PAGO", None
    return explicit, None, None


def _native_raw_fields(cfg) -> dict:
    # Checkout API utiliza EXCLUSIVAMENTE MP_NATIVE_*; cero herencia de Checkout Pro o variables históricas.
    return {
        "access_token": _secret_value(cfg.mp_native_access_token),
        "public_key": cfg.mp_native_public_key or None,
        "application_id": cfg.mp_native_application_id,
        "collector_id": cfg.mp_native_collector_id,
        "webhook_secret": _secret_value(cfg.mp_native_webhook_secret),
    }


def _build_pro_profile(cfg) -> tuple[PaymentProfile | None, ProfileStatus, str | None]:
    fields, source, mix_error = _pro_raw_fields(cfg)
    if mix_error:
        return None, "INCOMPATIBLE", mix_error
    if source is None:
        return None, "AUSENTE", "Perfil Checkout Pro sin configurar"
    required = ("access_token", "application_id", "collector_id", "webhook_secret")
    if not all(fields[k] is not None for k in required):
        return None, "INCOMPLETO", "Perfil Checkout Pro incompleto"
    profile = PaymentProfile(
        product="CHECKOUT_PRO",
        channel="HOSTED_CHECKOUT",
        environment=_environment_for(cfg),
        collector_id=fields["collector_id"],
        application_id=fields["application_id"],
        access_token=SecretStr(fields["access_token"]),
        public_key=fields["public_key"],
        webhook_secret=SecretStr(fields["webhook_secret"]),
        notification_url=cfg.mercado_pago_notification_url,
        success_url=cfg.mercado_pago_success_url,
        failure_url=cfg.mercado_pago_failure_url,
        pending_url=cfg.mercado_pago_pending_url,
        source=source,
    )
    return profile, "VALIDO", None


SANDBOX_SELLER = 3901701453
SANDBOX_APP = 1207026765573677
LEGACY_APP = 2493782390437208


def _build_native_profile(cfg) -> tuple[PaymentProfile | None, ProfileStatus, str | None]:
    fields = _native_raw_fields(cfg)
    if not any(v is not None for v in fields.values()):
        return None, "AUSENTE", "Perfil Checkout API nativo sin configurar"
    required = ("access_token", "public_key", "application_id", "collector_id", "webhook_secret")
    if not all(fields[k] is not None for k in required):
        return None, "INCOMPLETO", "Perfil Checkout API nativo incompleto"
    if cfg.app_env == "staging" and (
        fields["collector_id"] == SANDBOX_SELLER or fields["application_id"] in (LEGACY_APP, SANDBOX_APP)
    ) and (fields["collector_id"], fields["application_id"], _environment_for(cfg)) != (
        SANDBOX_SELLER, SANDBOX_APP, "test"
    ):
        return None, "INCOMPATIBLE", "Identidad Sandbox no verificada"
    profile = PaymentProfile(
        product="CHECKOUT_API",
        channel="MOBILE_NATIVE",
        environment=_environment_for(cfg),
        collector_id=fields["collector_id"],
        application_id=fields["application_id"],
        access_token=SecretStr(fields["access_token"]),
        public_key=fields["public_key"],
        webhook_secret=SecretStr(fields["webhook_secret"]),
        source="MP_NATIVE",
    )
    return profile, "VALIDO", None


def _cross_profile_conflict(pro: PaymentProfile | None, native: PaymentProfile | None) -> str | None:
    if pro is None or native is None:
        return None
    if pro.application_id == native.application_id:
        return "Checkout Pro y Checkout API deben utilizar Application ID distintos"
    if pro.webhook_secret.get_secret_value() == native.webhook_secret.get_secret_value():
        return "Checkout Pro y Checkout API deben utilizar secretos de webhook independientes"
    return None


class PaymentProfileRegistry:
    """Resuelve perfiles financieros inmutables sin estado global mutable."""

    @staticmethod
    def diagnose(cfg, product: ProductType) -> tuple[PaymentProfile | None, ProfileDiagnostic]:
        pro, pro_status, pro_reason = _build_pro_profile(cfg)
        native, native_status, native_reason = _build_native_profile(cfg)
        conflict = _cross_profile_conflict(pro, native)

        if product == "CHECKOUT_PRO":
            if conflict and pro is not None:
                return None, ProfileDiagnostic(
                    product=product,
                    status="INCOMPATIBLE",
                    creation_enabled=False,
                    reconciliation_available=False,
                    reason=conflict,
                )
            if pro is None:
                return None, ProfileDiagnostic(
                    product=product,
                    status=pro_status,
                    creation_enabled=False,
                    reconciliation_available=False,
                    reason=pro_reason,
                )
            creation_ok = bool(cfg.mercado_pago_enabled and _valid_https_urls(cfg))
            return pro, ProfileDiagnostic(
                product=product,
                status="VALIDO",
                creation_enabled=creation_ok,
                reconciliation_available=True,
                reason=None if creation_ok else "Creación Checkout Pro suspendida; conciliación disponible",
            )

        if conflict and native is not None:
            return None, ProfileDiagnostic(
                product=product,
                status="INCOMPATIBLE",
                creation_enabled=False,
                reconciliation_available=False,
                reason=conflict,
            )
        if native is None:
            return None, ProfileDiagnostic(
                product=product,
                status=native_status,
                creation_enabled=False,
                reconciliation_available=False,
                reason=native_reason,
            )
        return native, ProfileDiagnostic(
            product=product,
            status="VALIDO",
            creation_enabled=bool(cfg.mercado_pago_native_payments_enabled),
            reconciliation_available=True,
            reason=None if cfg.mercado_pago_native_payments_enabled else "Creación nativa suspendida; conciliación disponible",
        )

    @staticmethod
    def resolve(cfg, product: ProductType, *, for_creation: bool = False) -> PaymentProfile:
        profile, diag = PaymentProfileRegistry.diagnose(cfg, product)
        if profile is None:
            if product == "CHECKOUT_PRO":
                raise HTTPException(503, "Checkout Pro sin configurar")
            raise HTTPException(503, "Integración nativa sin configurar")
        if for_creation and not diag.creation_enabled:
            if product == "CHECKOUT_PRO":
                raise HTTPException(503, "Checkout Pro deshabilitado")
            raise HTTPException(503, "Pagos nativos pendientes de habilitación")
        if for_creation:
            from app.core import sandbox_identity
            sandbox_identity.verify(cfg, profile)
        return profile

    @staticmethod
    def resolve_for_attempt(cfg, row: dict) -> PaymentProfile:
        product: ProductType = row["producto"]
        profile = PaymentProfileRegistry.resolve(cfg, product, for_creation=False)
        solicitud = row.get("solicitud_orden") or {}
        context = solicitud.get("contexto") if isinstance(solicitud, dict) else None
        if product == "CHECKOUT_API":
            if not profile.matches_context(context):
                raise HTTPException(409, "Contexto financiero pendiente de revisión")
        elif context is not None and not profile.matches_context(context):
            raise HTTPException(409, "Contexto financiero pendiente de revisión")
        return profile

    @staticmethod
    def qa_access_allowed(cfg, actor_id: int | None) -> bool:
        allowlist = cfg.mercado_pago_native_qa_allowlist
        restricted = cfg.mercado_pago_native_qa_restricted
        if restricted:
            return actor_id is not None and actor_id in allowlist
        if allowlist:
            return actor_id is not None and actor_id in allowlist
        return True
