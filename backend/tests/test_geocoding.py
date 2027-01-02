from types import SimpleNamespace

import httpx
import pytest
from fastapi.testclient import TestClient
from pydantic import SecretStr

from app.core.auth import get_current_user
from app.core.roles import RoleID
from app.main import app
from app.modules.geocoding import service

SEARCH = "/geocoding/autocomplete"
REVERSE = "/geocoding/reverse"
SECRET = "geo-test-key"
POINT = {"lat": 20.17, "lon": -90.13}
ROW = dict(POINT, country_code="mx", result_type="street", street="Calle 20",
           housenumber="8", suburb="Centro", city="Hecelchakán",
           county="Municipio de Hecelchakán", state="Campeche", postcode="24800")


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setattr(service.settings, "geoapify_api_key", SecretStr(SECRET))
    monkeypatch.setattr(service, "_cache", service.OrderedDict())
    monkeypatch.setattr(service, "_windows", service.OrderedDict())
    monkeypatch.setitem(app.dependency_overrides, get_current_user,
                        lambda: SimpleNamespace(id=1, rol_id=RoleID.ADMINISTRADOR))
    with TestClient(app) as http:
        yield http


def mock(monkeypatch, handler):
    monkeypatch.setattr(service, "_transport", httpx.MockTransport(handler))


@pytest.mark.parametrize("path,params", [(SEARCH, {"q": "Calkiní"}), (REVERSE, POINT)])
def test_permissions(client, monkeypatch, path, params):
    monkeypatch.delitem(app.dependency_overrides, get_current_user)
    assert client.get(path, params=params).status_code == 401
    monkeypatch.setitem(app.dependency_overrides, get_current_user,
                        lambda: SimpleNamespace(id=2, rol_id=RoleID.EMPLEADO))
    assert client.get(path, params=params).status_code == 403


@pytest.mark.parametrize("city", ["Hecelchakán", "Calkiní", "Tijuana", "Guadalajara", "Oaxaca"])
def test_national_search(client, monkeypatch, city, caplog):
    calls = []

    def handler(request):
        params = request.url.params
        assert params["text"] == city
        assert params["filter"] == params["bias"] == "countrycode:mx"
        assert "lat" not in params and "lon" not in params
        assert params["apiKey"] == SECRET
        calls.append(1)
        return httpx.Response(200, json={"results": [
            dict(POINT, country_code="mx", result_type="city", city=city),
            dict(ROW, country_code="us"),
        ]})

    mock(monkeypatch, handler)
    caplog.set_level("DEBUG")
    for _ in range(2):
        result = client.get(SEARCH, params={"q": city})
        assert len(result.json()) == 1
        row = result.json()[0]
        assert row["localidad"] == city
        assert row["municipio"] is row["codigo_postal"] is row["colonia"] is None
        assert SECRET not in result.text
    assert SECRET not in caplog.text
    assert len(calls) == 1


def test_reverse(client, monkeypatch):
    mock(monkeypatch, lambda req: httpx.Response(200, json={"results": [ROW]}))
    assert client.get(REVERSE, params=POINT).json() == [dict(
        POINT, revisar_direccion=False, nombre=None, tipo="street", calle="Calle 20", numero_exterior="8",
        colonia="Centro", localidad="Hecelchakán", municipio="Hecelchakán",
        estado="Campeche", codigo_postal="24800")]
    assert service.normalize(dict(ROW, postcode="1234")).codigo_postal is None


@pytest.mark.parametrize("status,expected", [(403, 502), (429, 429), (500, 502), (200, 502), (0, 504)])
def test_failure(client, monkeypatch, status, expected):
    def handler(request):
        if not status:
            raise httpx.ReadTimeout(SECRET)
        return httpx.Response(status, text=SECRET)

    mock(monkeypatch, handler)
    result = client.get(REVERSE, params=POINT)
    assert result.status_code == expected
    assert SECRET not in result.text
    assert not service._cache


def test_validation_and_missing_key(client, monkeypatch):
    monkeypatch.setattr(service.settings, "geoapify_api_key", None)
    assert client.get(SEARCH, params={"q": "   "}).status_code == 422
    assert client.get(REVERSE, params={"lat": 91, "lon": 1}).status_code == 422
    assert client.get(REVERSE, params=POINT).status_code == 503


def test_quota_and_cache_expiry(client, monkeypatch):
    now = 1
    monkeypatch.setattr(service, "monotonic", lambda: now)
    mock(monkeypatch, lambda req: httpx.Response(200, json={"results": [ROW]}))
    for _ in range(30):
        assert client.get(REVERSE, params=POINT).status_code == 200
    assert client.get(SEARCH, params={"q": "Merida"}).status_code == 429
    now += 3601
    mock(monkeypatch, lambda req: httpx.Response(200, json={"results": []}))
    assert client.get(REVERSE, params=POINT).json() == []


def test_locality_before_municipality(client, monkeypatch):
    rows = [dict(ROW, city="Pomuch", postcode="24810"), ROW]
    mock(monkeypatch, lambda req: httpx.Response(200, json={"results": rows}))
    places = client.get(SEARCH, params={"q": "Calle 20, Hecelchakan, Campeche"}).json()
    assert [p["localidad"] for p in places] == ["Hecelchakán", "Pomuch"]


def test_nearest_without_mixing_conflicting_addresses(client, monkeypatch):
    rows = [dict(ROW, distance=16), dict(ROW, distance=12, postcode="24900",
                                      suburb=None, housenumber=None)]
    mock(monkeypatch, lambda req: httpx.Response(200, json={"results": rows}))
    place, = client.get(REVERSE, params=POINT).json()
    assert place["revisar_direccion"] is True
    assert place["codigo_postal"] == "24900"
    assert place["colonia"] is place["numero_exterior"] is None


def test_accent_variant_from_provider(client, monkeypatch):
    calls = []

    def handler(request):
        calls.append(request.url.params["text"])
        rows = [dict(ROW, city="Pomuch")] if len(calls) == 1 else [ROW]
        return httpx.Response(200, json={"results": rows})

    mock(monkeypatch, handler)
    places = client.get(SEARCH, params={"q": "Calle 20, Hecelchakan, Campeche"}).json()
    assert [p["localidad"] for p in places] == ["Hecelchakán", "Pomuch"]
    assert calls == ["Calle 20, Hecelchakan, Campeche", "Calle 20, Hecelchakán, Campeche"]
