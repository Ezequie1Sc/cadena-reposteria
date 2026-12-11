from sqlalchemy import text
from app.modules.auth.credentials import consume_code
from app.core.login import login_user
from app.modules.users.model import User


def test_credenciales_y_codigo_emitidos_en_v2(factory):
    with factory() as db:
        user = db.get(User, 2)
        assert (user.username, user.password_hash, user.session_version) == previous
        assert login_user(
            db, email=user.username, password="Credencial local previa V2"
        ).access_token
        consume_code(
            db, "alta.anterior", code, "Contraseña definitiva de prueba", "ACTIVACION"
        )
        assert login_user(
            db, email="alta.anterior", password="Contraseña definitiva de prueba"
        ).access_token
        assert (
            db.scalar(
                text("SELECT count(*) FROM gestion_interna.configuracion_reparto")
            )
            == 0
        )
        assert (
            db.scalar(text("SELECT version_num FROM alembic_version")) == "d36000100001"
        )
