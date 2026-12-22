"""Consumo concurrente de códigos en PostgreSQL local con migraciones reales."""
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier

from app.core.config import settings
from app.modules.auth import customer_codes


def test_single_reset_with_competing_clients(api, monkeypatch):
    monkeypatch.setattr(settings, "app_env", "staging")
    monkeypatch.setattr(settings, "resend_api_key", "synthetic")
    monkeypatch.setattr(settings, "correo_remitente", "noreply@example.com")
    messages = []
    monkeypatch.setattr(customer_codes, "deliver", lambda e, p, c: messages.append(c))
    email = "concurrent@example.com"
    root = "/auth/clientes/"

    def issue(purpose):
        response = api.post(root + "solicitar-codigo", json=dict(email=email, proposito=purpose))
        assert response.status_code == 202
        return dict(email=email, codigo=messages.pop())

    proof = api.post(root + "verificar-correo", json=issue("registro"))
    assert proof.status_code == 200
    account = dict(nombre="Ana", apellido="Paz", email=email, password="Dulces-del-sur-2026!")
    assert api.post("/auth/register", json={**account, **proof.json()}).status_code == 201
    data = issue("recuperacion")
    barrier = Barrier(2)

    def reset(index):
        barrier.wait(timeout=10)
        return api.post(root + "restablecer-contrasena",
                        json=dict(**data, password=f"Dulces-del-sur-2027!{index}")).status_code

    with ThreadPoolExecutor(max_workers=2) as pool:
        assert sorted(pool.map(reset, range(2))) == [204, 400]
