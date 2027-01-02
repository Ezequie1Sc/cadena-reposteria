"""Configuración validada; nunca contiene credenciales predeterminadas."""

import os
from typing import Literal
from urllib.parse import urlsplit

from pydantic import Field, SecretStr, ValidationError, field_validator, model_validator
from pydantic_core import InitErrorDetails, PydanticCustomError
from pydantic_settings import BaseSettings, SettingsConfigDict

from app.core.payment_profiles import PaymentProfileRegistry


# Solo una revisión de código posterior a la homologación puede levantar este bloqueo.
ANDROID_ORDERS_VALIDATED = False
CUSTOMERS_CARDS_VALIDATED = False


class Settings(BaseSettings):
    def __init__(self, **values):
        try:
            super().__init__(**values)
        except ValidationError as exc:
            sanitized = [
                InitErrorDetails(
                    type=PydanticCustomError("settings_validation_error", err["msg"]),
                    loc=err["loc"],
                    input="<redacted>",
                )
                for err in exc.errors(include_input=False)
            ]
            raise ValidationError.from_exception_data(
                title=self.__class__.__name__,
                line_errors=sanitized,
                hide_input=True,
            ) from None

    geoapify_api_key: SecretStr | None = Field(default=None, exclude=True)
    mercado_pago_environment: Literal["test", "production"] | None = None
    mercado_pago_homologacion: bool = False
    mercado_pago_native_qa_restricted: bool = False
    mercado_pago_native_qa_allowlist: list[int] = Field(default_factory=list)

    @property
    def homologacion_aislada(self) -> bool:
        return (self.mercado_pago_homologacion and self.mercado_pago_environment == "test"
                and self.app_env in {"test", "staging"})

    @property
    def financial_context(self) -> dict:
        profile, _ = PaymentProfileRegistry.diagnose(self, "CHECKOUT_API")
        if profile is not None:
            return profile.financial_context
        pro_profile, _ = PaymentProfileRegistry.diagnose(self, "CHECKOUT_PRO")
        if pro_profile is not None:
            return pro_profile.financial_context
        return {"comercio": self.mp_native_collector_id or self.mp_pro_collector_id or self.mercado_pago_collector_id,
                "aplicacion": self.mp_native_application_id or self.mp_pro_application_id or self.mercado_pago_application_id,
                "ambiente": self.mercado_pago_environment or (
                    "production" if self.app_env == "production" else "test")}

    refresh_token_days: int = Field(30, ge=1, le=180)
    google_client_ids: list[str] = Field(default_factory=list)
    google_presenter_ids: list[str] = Field(default_factory=list)
    google_require_nonce: bool = True

    # Flags de habilitación independientes
    mercado_pago_enabled: bool = False
    mercado_pago_native_payments_enabled: bool = False
    mercado_pago_saved_cards_enabled: bool = False

    # Vinculación del propietario, aislada de los perfiles de cobro
    mp_oauth_owner_id: int | None = Field(None, gt=0)
    mp_oauth_client_id: int | None = Field(None, gt=0)
    mp_oauth_client_secret: SecretStr | None = Field(None, repr=False)
    mp_oauth_redirect_uri: str | None = None
    mp_oauth_encryption_key: SecretStr | None = Field(None, repr=False)

    # Perfil Checkout Pro explícito (V3.6.2)
    mp_pro_access_token: SecretStr | None = Field(None, repr=False)
    mp_pro_public_key: str | None = Field(None, repr=False)
    mp_pro_application_id: int | None = Field(None, gt=0)
    mp_pro_collector_id: int | None = Field(None, gt=0)
    mp_pro_webhook_secret: SecretStr | None = Field(None, repr=False)

    # Perfil Checkout API nativo exclusivo (V3.6.2 — sin herencia de variables históricas)
    mp_native_access_token: SecretStr | None = Field(None, repr=False)
    mp_native_public_key: str | None = Field(None, repr=False)
    mp_native_application_id: int | None = Field(None, gt=0)
    mp_native_collector_id: int | None = Field(None, gt=0)
    mp_native_webhook_secret: SecretStr | None = Field(None, repr=False)

    # Variables históricas compatibles únicamente con Checkout Pro durante la transición
    mercado_pago_public_key: str | None = Field(None, repr=False)
    mercado_pago_access_token: SecretStr | None = Field(None, repr=False)
    mercado_pago_webhook_secret: SecretStr | None = Field(None, repr=False)
    mercado_pago_native_webhook_secret: SecretStr | None = Field(None, repr=False)
    mercado_pago_collector_id: int | None = Field(None, gt=0)
    mercado_pago_application_id: int | None = Field(None, gt=0)
    mercado_pago_notification_url: str | None = None
    mercado_pago_success_url: str | None = None
    mercado_pago_failure_url: str | None = None
    mercado_pago_pending_url: str | None = None
    # Diagnóstico HMAC temporal V3.6.7: solo Staging, desactivado por defecto, nunca autentica.
    mp_webhook_hmac_diagnostics: bool = False
    mp_webhook_hmac_diagnostics_cross_profile: bool = False

    @property
    def native_payments_available(self) -> bool:
        profile, diag = PaymentProfileRegistry.diagnose(self, "CHECKOUT_API")
        return bool(
            (ANDROID_ORDERS_VALIDATED or self.homologacion_aislada)
            and self.mercado_pago_native_payments_enabled
            and profile is not None
            and diag.status == "VALIDO"
        )

    @property
    def saved_cards_available(self) -> bool:
        profile, diag = PaymentProfileRegistry.diagnose(self, "CHECKOUT_API")
        return bool(
            (CUSTOMERS_CARDS_VALIDATED or self.homologacion_aislada)
            and self.mercado_pago_saved_cards_enabled
            and profile is not None
            and diag.status == "VALIDO"
        )

    def native_payments_available_for(self, actor_id: int | None) -> bool:
        return self.native_payments_available and PaymentProfileRegistry.qa_access_allowed(self, actor_id)

    def saved_cards_available_for(self, actor_id: int | None) -> bool:
        return self.saved_cards_available and PaymentProfileRegistry.qa_access_allowed(self, actor_id)

    @model_validator(mode="after")
    def checkout_configuration(self):
        if self.mercado_pago_environment and (
            (self.app_env == "production") != (self.mercado_pago_environment == "production")
        ):
            raise ValueError("El ambiente financiero debe corresponder al entorno de la aplicación")
        pro_profile, pro_diag = PaymentProfileRegistry.diagnose(self, "CHECKOUT_PRO")
        native_profile, native_diag = PaymentProfileRegistry.diagnose(self, "CHECKOUT_API")
        if pro_diag.status == "INCOMPATIBLE":
            raise ValueError(pro_diag.reason or "Configuración de Checkout Pro incompatible")
        if native_diag.status == "INCOMPATIBLE":
            raise ValueError(native_diag.reason or "Configuración de Checkout API incompatible")
        if self.mercado_pago_enabled:
            if pro_profile is None:
                raise ValueError("Configuración de Mercado Pago incompleta")
            for url in (self.mercado_pago_notification_url, self.mercado_pago_success_url,
                        self.mercado_pago_failure_url, self.mercado_pago_pending_url):
                parts = urlsplit(url or "")
                if parts.scheme != "https" or not parts.hostname or parts.username or parts.password or parts.fragment or parts.query:
                    raise ValueError("Checkout requiere URLs HTTPS sin credenciales, fragmentos ni parámetros")
        return self
    osrm_base_url: str | None = None
    routing_timeout_seconds: float = Field(3, gt=0, le=15)
    db_pool_size: int = Field(5, ge=1, le=100)
    db_max_overflow: int = Field(5, ge=0, le=100)
    db_pool_timeout: int = Field(30, ge=1, le=120)
    db_pool_recycle: int = Field(300, ge=30, le=86400)
    db_transaction_pooler: bool = False
    quote_minutes: int = Field(10, ge=1, le=60)
    reserva_minutos: int = Field(30, ge=1, le=1440)
    administracion_habilitada: bool = False
    correo_clave_cifrado: str | None = Field(default=None, repr=False)
    resend_api_key: str | None = Field(default=None, repr=False)
    correo_remitente: str | None = None
    portal_url: str | None = None
    supabase_storage_key: str | None = Field(default=None, repr=False)
    image_webp_quality: int = Field(85, ge=1, le=100)
    image_output_max_bytes: int = Field(5 * 1024 * 1024, ge=1, le=10 * 1024 * 1024)
    app_name: str = "Sistema de Gestión de Repostería"
    app_env: Literal["development", "test", "staging", "production"] = "development"
    debug: bool = False
    database_url: str = Field(repr=False)
    # Optional migration-only credential. DATABASE_URL is never rewritten.
    migration_database_url: str | None = Field(default=None, repr=False)
    # Legacy optional integration, not used by API routes.
    supabase_url: str | None = None
    supabase_key: str | None = Field(default=None, repr=False)
    jwt_secret_key: str = Field(min_length=32, repr=False)
    jwt_algorithm: Literal["HS256", "HS384", "HS512"] = "HS256"
    jwt_access_token_expire_minutes: int = Field(default=30, ge=1, le=1440)
    activacion_horas: int = Field(default=24, ge=1, le=168)
    restablecimiento_minutos: int = Field(default=30, ge=1, le=120)
    codigo_max_intentos: int = Field(default=5, ge=1, le=10)
    cors_origins: list[str] = Field(default_factory=list)
    docs_enabled: bool = True

    model_config = SettingsConfigDict(
        env_file=None if os.environ.get("APP_ENV") == "test" else ".env",
        env_file_encoding="utf-8", extra="ignore", hide_input_in_errors=True
    )

    @field_validator("jwt_secret_key")
    @classmethod
    def validate_secret(cls, value: str) -> str:
        if len(set(value)) < 12 or value.lower().startswith(
            ("change", "replace", "cambiar", "reemplazar")
        ):
            raise ValueError("Genera una clave JWT aleatoria de al menos 32 caracteres")
        return value

    @field_validator("cors_origins")
    @classmethod
    def validate_origins(cls, values: list[str]) -> list[str]:
        for origin in values:
            parts = urlsplit(origin)
            if (
                parts.scheme not in {"http", "https"}
                or not parts.netloc
                or parts.username
                or parts.password
                or parts.path
                or parts.query
                or parts.fragment
            ):
                raise ValueError(
                    "CORS requiere orígenes explícitos sin rutas ni comodines"
                )
        return values

    @model_validator(mode="after")
    def production_settings(self):
        if self.app_env in {"staging", "production"} and self.debug:
            raise ValueError("DEBUG debe ser false fuera de desarrollo")
        diagnostics = self.mp_webhook_hmac_diagnostics or self.mp_webhook_hmac_diagnostics_cross_profile
        if diagnostics and self.app_env != "staging":
            raise ValueError("El diagnóstico HMAC solo puede activarse en Staging")
        if self.mp_webhook_hmac_diagnostics_cross_profile and not self.mp_webhook_hmac_diagnostics:
            raise ValueError("El diagnóstico entre perfiles requiere MP_WEBHOOK_HMAC_DIAGNOSTICS")
        return self


settings = Settings()
