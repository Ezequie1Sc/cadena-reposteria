"""Guard de identidad Sandbox de Mercado Pago (ambiente de demostración en Staging)."""

import logging
from uuid import uuid4

import httpx
import pytest
from fastapi import HTTPException
from pydantic import SecretStr

from app.core import sandbox_identity
from app.core.config import settings
from app.core.payment_profiles import PaymentProfileRegistry
from app.modules.payments import mercado_pago
from app.modules.payments.native_routes import capabilities

SELLER, NATIVE_APP = 3901701453, 1207026765573677
PRO_SELLER, PRO_APP = 3901709999, 1207026765579999
NATIVE_TOKEN = "fixture-native-token-sandbox-0001"
PRO_TOKEN = "fixture-pro-token-sandbox-0002"


@pytest.fixture
def demo(monkeypatch):
    """Staging configurado como ambiente de demostración con ambos productos."""
    values = {
        "app_env": "staging",
        "mercado_pago_environment": "test",
        "mercado_pago_homologacion": True,
        "mercado_pago_native_payments_enabled": True,
        "mercado_pago_saved_cards_enabled": False,
        "mercado_pago_native_qa_restricted": False,
        "mercado_pago_native_qa_allowlist": [],
        "mp_native_access_token": SecretStr(NATIVE_TOKEN),
        "mp_native_public_key": "fixture-native-public-key",
        "mp_native_collector_id": SELLER,
        "mp_native_application_id": NATIVE_APP,
        "mp_native_webhook_secret": SecretStr("fixture-native-secret"),
        "mercado_pago_enabled": True,
        "mp_pro_access_token": SecretStr(PRO_TOKEN),
        "mp_pro_collector_id": PRO_SELLER,
        "mp_pro_application_id": PRO_APP,
        "mp_pro_webhook_secret": SecretStr("fixture-pro-secret"),
        "mercado_pago_notification_url": "https://demo.example.test/webhooks/mercado-pago",
        "mercado_pago_success_url": "https://demo.example.test/pago/exitoso",
        "mercado_pago_failure_url": "https://demo.example.test/pago/rechazado",
        "mercado_pago_pending_url": "https://demo.example.test/pago/pendiente",
    }
    for name, value in values.items():
        monkeypatch.setattr(settings, name, value)
    # fileConfig de Alembic desactiva los loggers existentes cuando otra prueba ejecuta migraciones.
    monkeypatch.setattr(sandbox_identity.logger, "disabled", False)
    sandbox_identity.reset()
    yield
    sandbox_identity.reset()


@pytest.fixture
def owners(monkeypatch):
    """Simula GET /users/me: token → respuesta. Registra cada llamada al proveedor."""
    table, calls = {}, []

    def handler(request: httpx.Request):
        token = request.headers["Authorization"].removeprefix("Bearer ")
        calls.append(request.url.path)
        result = table.get(token, httpx.Response(401, json={"message": "invalid_token"}))
        if isinstance(result, Exception):
            raise result
        return result

    monkeypatch.setattr(
        sandbox_identity,
        "_client",
        httpx.Client(base_url="https://api.mercadopago.com", transport=httpx.MockTransport(handler)),
    )
    return table, calls


@pytest.fixture
def provider_untouched(monkeypatch):
    def forbidden(*args, **kwargs):
        raise AssertionError("No debe contactarse la API de pagos")

    monkeypatch.setattr(mercado_pago.client, "request", forbidden)


def resolve(product):
    return PaymentProfileRegistry.resolve(settings, product, for_creation=True)


def rejected(product):
    with pytest.raises(HTTPException) as exc:
        resolve(product)
    assert exc.value.status_code == 503 and exc.value.detail == sandbox_identity.REJECTED


# 1. Identidad Sandbox autorizada.
def test_authorized_sandbox_identity_is_verified_once(demo, owners):
    table, calls = owners
    table[NATIVE_TOKEN] = httpx.Response(200, json={"id": SELLER, "site_id": "MLM"})
    profile = resolve("CHECKOUT_API")
    assert (profile.collector_id, profile.application_id) == (SELLER, NATIVE_APP)
    assert calls == ["/users/me"]
    resolve("CHECKOUT_API")
    assert calls == ["/users/me"], "la verificación exitosa se reutiliza durante su vigencia"


# 2. Vendedor incorrecto: el token pertenece a otra cuenta aunque las variables declaren el Sandbox.
def test_token_of_another_seller_is_rejected(demo, owners, caplog):
    table, _ = owners
    table[NATIVE_TOKEN] = httpx.Response(200, json={"id": 123456789})
    with caplog.at_level(logging.WARNING):
        rejected("CHECKOUT_API")
    assert "reason=seller_mismatch" in caplog.text


# 3. Aplicación incorrecta: rechazo antes de crear y rechazo de la respuesta del proveedor.
def test_wrong_application_is_rejected(demo, owners, monkeypatch):
    table, calls = owners
    table[NATIVE_TOKEN] = httpx.Response(200, json={"id": SELLER})
    table[PRO_TOKEN] = httpx.Response(200, json={"id": PRO_SELLER})
    # Checkout API: la identidad Sandbox parcial ya se bloquea al resolver el perfil.
    monkeypatch.setattr(settings, "mp_native_application_id", NATIVE_APP + 1)
    with pytest.raises(HTTPException) as exc:
        resolve("CHECKOUT_API")
    assert exc.value.status_code == 503 and calls == []
    # Checkout Pro: con su vendedor fijado, una aplicación distinta no se acepta.
    monkeypatch.setitem(sandbox_identity.AUTHORIZED, "CHECKOUT_PRO", frozenset({(PRO_SELLER, PRO_APP)}))
    monkeypatch.setattr(settings, "mp_pro_application_id", PRO_APP + 1)
    rejected("CHECKOUT_PRO")
    assert calls == [], "la identidad no fijada se rechaza sin contactar al proveedor"
    # La aplicación informada por Mercado Pago (client_id / application_id) debe coincidir.
    monkeypatch.setattr(settings, "mp_native_application_id", NATIVE_APP)
    profile = resolve("CHECKOUT_API")
    assert sandbox_identity.application_confirmed(settings, profile, NATIVE_APP)
    assert sandbox_identity.application_confirmed(settings, profile, str(NATIVE_APP))
    assert not sandbox_identity.application_confirmed(settings, profile, NATIVE_APP + 1)
    assert not sandbox_identity.application_confirmed(settings, profile, None)


# 4. Credenciales comerciales en Staging.
def test_commercial_credentials_in_staging_are_rejected(demo, owners, monkeypatch):
    table, calls = owners
    # Ambiente financiero comercial declarado en Staging: no hay perfil utilizable.
    monkeypatch.setattr(settings, "mercado_pago_environment", "production")
    with pytest.raises(HTTPException):
        resolve("CHECKOUT_API")
    # Aunque un perfil comercial llegara al guard, se rechaza sin contactar al proveedor.
    monkeypatch.setattr(settings, "mercado_pago_environment", "test")
    profile, _ = PaymentProfileRegistry.diagnose(settings, "CHECKOUT_API")
    commercial = profile.model_copy(update={"environment": "production"})
    with pytest.raises(HTTPException) as exc:
        sandbox_identity.verify(settings, commercial)
    assert exc.value.detail == sandbox_identity.REJECTED and calls == []
    # Token comercial con IDs Sandbox declarados: Mercado Pago revela el titular real.
    table[NATIVE_TOKEN] = httpx.Response(200, json={"id": 987654321, "site_id": "MLM"})
    rejected("CHECKOUT_API")


# 5. Identidad desconocida.
@pytest.mark.parametrize("seller,app", [(123, 321), (SELLER, 2493782390437208), (999, NATIVE_APP)])
def test_unknown_identity_is_rejected_without_network(demo, owners, monkeypatch, seller, app):
    _, calls = owners
    profile, _ = PaymentProfileRegistry.diagnose(settings, "CHECKOUT_API")
    unknown = profile.model_copy(update={"collector_id": seller, "application_id": app})
    with pytest.raises(HTTPException):
        sandbox_identity.verify(settings, unknown)
    assert calls == []


# 6. Fallo de verificación del proveedor: fail-closed y sin caché del fallo.
@pytest.mark.parametrize(
    "response",
    [
        httpx.ConnectError("sin red"),
        httpx.ReadTimeout("tiempo agotado"),
        httpx.Response(500, json={"message": "error"}),
        httpx.Response(401, json={"message": "invalid_token"}),
        httpx.Response(200, content=b"no-json"),
        httpx.Response(200, json={"nickname": "sin id"}),
        httpx.Response(200, json={"id": True}),
        httpx.Response(200, json=[SELLER]),
    ],
)
def test_provider_failure_blocks_creation(demo, owners, response, caplog):
    table, calls = owners
    table[NATIVE_TOKEN] = response
    with caplog.at_level(logging.WARNING):
        rejected("CHECKOUT_API")
    assert "reason=provider_unverifiable" in caplog.text
    rejected("CHECKOUT_API")
    assert len(calls) == 2, "un fallo nunca se recuerda como verificación"
    assert NATIVE_TOKEN not in caplog.text


# 7. Configuración incompleta.
@pytest.mark.parametrize("missing", ["access_token", "public_key", "collector_id", "application_id", "webhook_secret"])
def test_incomplete_configuration_cannot_create(demo, owners, monkeypatch, missing):
    _, calls = owners
    monkeypatch.setattr(settings, "mp_native_" + missing, None)
    with pytest.raises(HTTPException) as exc:
        resolve("CHECKOUT_API")
    assert exc.value.status_code == 503 and calls == []
    with pytest.raises(HTTPException):
        sandbox_identity.verify(settings, None)
    caps = capabilities(type("Client", (), {"id": 7})())
    assert not caps.pagos_nativos and caps.public_key is None


# 8. Aislamiento entre Checkout Pro y Checkout API.
def test_checkout_pro_and_checkout_api_are_verified_independently(demo, owners, monkeypatch):
    table, calls = owners
    table[NATIVE_TOKEN] = httpx.Response(200, json={"id": SELLER})
    table[PRO_TOKEN] = httpx.Response(200, json={"id": PRO_SELLER})
    resolve("CHECKOUT_API")
    # Checkout Pro no hereda la verificación nativa: su identidad aún no está autorizada.
    rejected("CHECKOUT_PRO")
    caps = capabilities(type("Client", (), {"id": 7})())
    assert caps.pagos_nativos and not caps.checkout_pro and not caps.tarjetas_guardadas
    # Aunque Pro usara el mismo vendedor que la app nativa, su aplicación debe estar fijada.
    monkeypatch.setattr(settings, "mp_pro_collector_id", SELLER)
    rejected("CHECKOUT_PRO")
    # Al fijar la identidad Pro, su token se verifica por separado.
    monkeypatch.setitem(sandbox_identity.AUTHORIZED, "CHECKOUT_PRO", frozenset({(PRO_SELLER, PRO_APP)}))
    monkeypatch.setattr(settings, "mp_pro_collector_id", PRO_SELLER)
    calls.clear()
    assert resolve("CHECKOUT_PRO").application_id == PRO_APP
    assert calls == ["/users/me"]
    # Un token Pro que pertenece al vendedor nativo no coincide con el vendedor Pro fijado.
    table[PRO_TOKEN] = httpx.Response(200, json={"id": SELLER})
    sandbox_identity.reset()
    rejected("CHECKOUT_PRO")


# 9. Producción conserva su comportamiento: sin guard Sandbox ni llamadas adicionales.
def test_production_is_unchanged(demo, owners, monkeypatch):
    _, calls = owners
    monkeypatch.setattr(settings, "app_env", "production")
    monkeypatch.setattr(settings, "mercado_pago_environment", "production")
    monkeypatch.setattr(settings, "mercado_pago_homologacion", False)
    monkeypatch.setattr(settings, "mp_pro_collector_id", 555)
    monkeypatch.setattr(settings, "mp_pro_application_id", 777)
    profile = resolve("CHECKOUT_PRO")
    assert (profile.environment, profile.collector_id) == ("production", 555)
    assert calls == []
    caps = capabilities(type("Client", (), {"id": 7})())
    assert caps.checkout_pro is True and caps.pagos_nativos is False
    assert sandbox_identity.application_confirmed(settings, profile, None)
    monkeypatch.setattr(settings, "app_env", "test")
    assert not sandbox_identity.required(settings)


# 10. Con el guard fallando no se inicia ningún pago.
def test_payment_routes_do_not_start_when_guard_fails(
    demo, owners, provider_untouched, security_client, security_db, headers
):
    from app.modules.payments.model import Payment

    table, _ = owners
    table[NATIVE_TOKEN] = httpx.ConnectError("sin red")
    native = security_client.post(
        "/movil/pedidos/1/pagos-nativos",
        headers={**headers(3), "Idempotency-Key": str(uuid4())},
        json={"token": "syntheticPaymentToken", "marca": "visa", "tipo": "credit_card"},
    )
    assert native.status_code == 503 and native.json()["detail"] == sandbox_identity.REJECTED
    pro = security_client.post(
        "/movil/pedidos/1/checkout-pro",
        headers={**headers(3), "Idempotency-Key": str(uuid4())},
    )
    assert pro.status_code == 503 and pro.json()["detail"] == sandbox_identity.REJECTED
    assert security_db.query(Payment).filter(Payment.proveedor == "MERCADO_PAGO").count() == 0


# 11. Identidad Sandbox real de Checkout Pro: mismo vendedor de prueba, aplicación propia.
PINNED_PRO_APP = 1478166553089844


def test_pinned_checkout_pro_identity_stays_independent_from_checkout_api(demo, owners, monkeypatch):
    assert sandbox_identity.AUTHORIZED["CHECKOUT_PRO"] == frozenset({(SELLER, PINNED_PRO_APP)})
    assert sandbox_identity.AUTHORIZED["CHECKOUT_API"] == frozenset({(SELLER, NATIVE_APP)})
    table, calls = owners
    monkeypatch.setattr(settings, "mp_pro_collector_id", SELLER)
    monkeypatch.setattr(settings, "mp_pro_application_id", PINNED_PRO_APP)
    table[NATIVE_TOKEN] = httpx.Response(200, json={"id": SELLER})
    table[PRO_TOKEN] = httpx.Response(200, json={"id": SELLER})
    # Cada producto verifica su propio token, aunque compartan vendedor.
    assert resolve("CHECKOUT_PRO").application_id == PINNED_PRO_APP
    assert resolve("CHECKOUT_API").application_id == NATIVE_APP
    assert calls == ["/users/me", "/users/me"]
    caps = capabilities(type("Client", (), {"id": 7})())
    assert caps.checkout_pro and caps.pagos_nativos and not caps.tarjetas_guardadas
    # La aplicación Pro no autoriza el producto nativo ni la nativa autoriza Checkout Pro.
    profile = resolve("CHECKOUT_PRO")
    assert not sandbox_identity.authorized(profile.model_copy(update={"product": "CHECKOUT_API"}))
    assert not sandbox_identity.authorized(profile.model_copy(update={"application_id": NATIVE_APP}))
    # La respuesta del proveedor debe informar la aplicación Pro.
    assert sandbox_identity.application_confirmed(settings, profile, PINNED_PRO_APP)
    assert not sandbox_identity.application_confirmed(settings, profile, NATIVE_APP)
    # Un token Pro de otra cuenta se rechaza aunque los IDs declarados sean los fijados.
    table[PRO_TOKEN] = httpx.Response(200, json={"id": 123456789})
    sandbox_identity.reset()
    rejected("CHECKOUT_PRO")
    # Fuera del ambiente de prueba la identidad fijada no habilita la creación.
    assert not sandbox_identity.authorized(profile.model_copy(update={"environment": "production"}))
    # Reutilizar el secreto de webhook nativo sigue bloqueando Checkout Pro.
    table[PRO_TOKEN] = httpx.Response(200, json={"id": SELLER})
    monkeypatch.setattr(settings, "mp_pro_webhook_secret", SecretStr("fixture-native-secret"))
    with pytest.raises(HTTPException):
        resolve("CHECKOUT_PRO")
