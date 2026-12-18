"""Diagnóstico HMAC temporal V3.6.7. Retirar tras identificar la causa del 401.

Solo se ejecuta después de un hmac_mismatch, en Staging y con MP_WEBHOOK_HMAC_DIAGNOSTICS=true.
Nunca autentica: el verificador original lanza el 401 de todos modos. Solo registra booleanos;
nunca secretos, firmas, digests, manifiestos ni identificadores. Sin red ni base de datos.

Limitaciones de interpretación de los booleanos:
- Un true identifica la variante con la que firmó el emisor para esa entrega. No prueba que
  todas las entregas firmen igual ni autoriza aceptar esa variante: cualquier corrección exige
  un cambio revisado aparte.
- Todos en false no distingue entre rotación, secreto de otra aplicación, modo de prueba frente
  a productivo o una variante no contemplada. Requiere confirmar con Mercado Pago.
- original_match es un control (manifiesto canónico, id en minúsculas): debería ser siempre
  false. raw_case_resource_match=true indica un emisor que firmó el id sin normalizar. Un
  true en original_match indicaría un defecto del
  diagnóstico, no una firma válida.
- env_present / env_matches_resolved solo leen os.environ del proceso. Un valor cargado desde
  .env aparece como env_present=false. Comparan contra el valor resuelto, no contra el panel.
- dup_* solo observan lo que llega a ASGI: un proxy que fusiona duplicados no se detecta.
- alternate_profile_match=na significa no evaluado (flag inactivo u otro perfil sin secreto).
- Usar solo entregas auténticas: vectores sintéticos no prueban el comportamiento del emisor.
"""
import hashlib
import hmac
import os

from app.core.config import settings

_ENV_BY_SOURCE = {
    "MP_NATIVE": "MP_NATIVE_WEBHOOK_SECRET",
    "MP_PRO": "MP_PRO_WEBHOOK_SECRET",
    "LEGACY_MERCADO_PAGO": "MERCADO_PAGO_WEBHOOK_SECRET",
}


def enabled(cfg=settings) -> bool:
    return cfg.app_env == "staging" and bool(cfg.mp_webhook_hmac_diagnostics)


def _matches(secret, resource, request_id, ts, digest, *, canonical=True) -> bool:
    # Same canonical manifest as verify_signature: alphanumeric ids in lowercase.
    rid = resource.lower() if canonical else resource
    manifest = f"id:{rid};request-id:{request_id};ts:{ts};"
    expected = hmac.new(secret.encode(), manifest.encode(), hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected, digest)


def _flag(value) -> str:
    return "na" if value is None else ("true" if value else "false")


def _alternate_secret(cfg, product):
    from app.core.payment_profiles import _native_raw_fields, _pro_raw_fields
    raw = _pro_raw_fields(cfg)[0]["webhook_secret"] if product == "CHECKOUT_API" \
        else _native_raw_fields(cfg)["webhook_secret"]
    return raw if isinstance(raw, str) and raw else None


def build(request, profile, product, cfg=settings):
    """Devuelve el callback para verify_signature, o None si el diagnóstico está inactivo."""
    if not enabled(cfg):
        return None

    def diagnose(*, resource, request_id, ts, digest, secret, log):
        try:
            env_name = _ENV_BY_SOURCE.get(getattr(profile, "source", None))
            env_value = os.environ.get(env_name) if env_name else None
            alternate = _alternate_secret(cfg, product) if cfg.mp_webhook_hmac_diagnostics_cross_profile else None
            fields = {
                "original_match": _matches(secret, resource, request_id, ts, digest),
                "trimmed_secret_match": _matches(secret.strip(), resource, request_id, ts, digest),
                "raw_case_resource_match": _matches(secret, resource, request_id, ts, digest, canonical=False),
                "alternate_profile_match": None if alternate is None
                else _matches(alternate, resource, request_id, ts, digest),
                "secret_edge_whitespace": secret != secret.strip(),
                "secret_has_newline": "\n" in secret or "\r" in secret,
                "secret_inner_whitespace": any(c.isspace() for c in secret.strip()),
                "env_present": env_value is not None,
                "env_matches_resolved": None if env_value is None
                else hmac.compare_digest(env_value.encode(), secret.encode()),
                "dup_data_id": len(request.query_params.getlist("data.id")) > 1,
                "dup_signature": len(request.headers.getlist("x-signature")) > 1,
                "dup_request_id": len(request.headers.getlist("x-request-id")) > 1,
            }
            log("diagnostic", product, **{k: _flag(v) for k, v in fields.items()})
        except Exception as exc:  # El diagnóstico nunca altera el flujo de rechazo.
            log("diagnostic_error", product, error=type(exc).__name__)

    return diagnose
