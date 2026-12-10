from concurrent.futures import ThreadPoolExecutor
from threading import Barrier

from fastapi import HTTPException
from sqlalchemy import func, select

from app.modules.auth import sessions
from app.modules.users.model import User
from app.modules.auth import google
from app.modules.customers.model import Customer


def test_concurrent_refresh_revokes_family(factory):
    with factory() as db:
        user = db.get(User, 1)
        secret = sessions.issue(db, user)["refresh_token"]
    barrier = Barrier(2)

    def renew():
        with factory() as db:
            barrier.wait(timeout=10)
            try:
                sessions.rotate(db, secret)
                return 200
            except HTTPException as error:
                return error.status_code

    with ThreadPoolExecutor(max_workers=2) as executor:
        futures = [executor.submit(renew) for _ in range(2)]
        assert sorted(f.result(timeout=15) for f in futures) == [200, 401]
    with factory() as db:
        assert db.scalar(select(sessions.DeviceSession.revocada)) is True


def test_concurrent_federated_registration(factory, monkeypatch):
    from app.core.config import settings
    monkeypatch.setattr(settings, "google_client_ids", ["test-client"])
    claims = google.IdentityClaims(sub="same-sub", email="concurrent@example.org")
    with factory() as db:
        challenges = [google.challenge(db) for _ in range(2)]
    barrier = Barrier(2)

    def register(nonce):
        with factory() as db:
            barrier.wait(timeout=10)
            try:
                google.resolve(db, claims.model_copy(update={"nonce":nonce}))
                db.commit()
                return 200
            except HTTPException as error:
                return error.status_code

    with ThreadPoolExecutor(max_workers=2) as executor:
        futures = [executor.submit(register, nonce) for nonce in challenges]
        results = [f.result(timeout=15) for f in futures]
        assert 200 in results and set(results) <= {200, 409}
    with factory() as db:
        uid = db.scalar(select(google.GoogleIdentity.usuario_id).where(google.GoogleIdentity.sub == claims.sub))
        assert db.get(User, uid).rol_id == 3
        assert db.scalar(select(func.count()).select_from(Customer).where(Customer.usuario_id == uid)) == 1
