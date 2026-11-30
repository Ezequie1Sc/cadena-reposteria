"""Herramientas de consola para el primer administrador y la recuperación de emergencia."""

import argparse
from getpass import getpass

from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError

import app.db.models  # registra los destinos de claves foráneas en el proceso CLI
from app.core.roles import RoleID, catalog_role_active
from app.core.security import hash_password
from app.db.session import SessionLocal
from app.modules.auth.audit import record_event
from app.modules.auth.credentials import issue_code
from app.modules.auth.identity import normalize_email, normalize_username, validate_new_password
from app.modules.users.model import User
from app.shared.models.role_reference import roles_reference


def lock_admin_catalog(db):
    db.scalar(select(roles_reference.c.id).where(
        roles_reference.c.id == RoleID.ADMINISTRADOR
    ).with_for_update())
    if catalog_role_active(db, RoleID.ADMINISTRADOR) is not True:
        raise SystemExit("El rol Administrador no está disponible.")


def main() -> None:
    """Crea la primera cuenta en una instalación migrada, sin escribir al iniciar FastAPI."""
    with SessionLocal() as db:
        if catalog_role_active(db, RoleID.ADMINISTRADOR) is not True:
            raise SystemExit("El rol Administrador no está disponible.")
    print("Alta inicial en la base de datos configurada para el backend.")
    nombre, apellido = input("Nombre: ").strip(), input("Apellido: ").strip()
    if not all(1 <= len(field) <= 100 for field in (nombre, apellido)):
        raise SystemExit("Nombre y apellido admiten entre 1 y 100 caracteres.")
    try:
        username = normalize_username(input("Username: "))
        email_input = input("Correo opcional: ").strip()
        email = normalize_email(email_input) if email_input else None
        password = getpass("Contraseña personal: ")
        validate_new_password(password)
    except ValueError as exc:
        raise SystemExit(str(exc)) from None
    if password != getpass("Confirmar contraseña: "):
        raise SystemExit("Las contraseñas no coinciden.")
    if input("Escribe CREAR ADMIN para confirmar: ").strip() != "CREAR ADMIN":
        return
    digest = hash_password(password)
    try:
        with SessionLocal() as db:
            lock_admin_catalog(db)
            if db.scalar(select(User.id).where(User.rol_id == RoleID.ADMINISTRADOR).limit(1)):
                raise SystemExit("Ya existe un administrador.")
            admin = User(nombre=nombre, apellido=apellido, username=username, email=email,
                         password_hash=digest, rol_id=RoleID.ADMINISTRADOR, activo=True)
            db.add(admin)
            db.flush()
            record_event(db, None, admin.id, "ALTA_INICIAL_CLI")
            db.commit()
    except IntegrityError:
        raise SystemExit("No se pudo crear la cuenta. Revisa identificadores y restricciones.") from None
    print("Administrador creado.")


def recover() -> None:
    """Emite una credencial de recuperación para el único administrador operativo."""
    username = normalize_username(input("Username del administrador activo verificado: "))
    if input("Escribe RECUPERAR ACCESO para confirmar: ").strip() != "RECUPERAR ACCESO":
        return
    with SessionLocal() as db:
        lock_admin_catalog(db)
        active = (User.rol_id == RoleID.ADMINISTRADOR, User.activo.is_(True),
                  User.password_hash.is_not(None))
        user = db.scalar(select(User).where(*active, User.username == username).with_for_update())
        if user is None or db.scalar(select(func.count(User.id)).where(*active)) != 1:
            raise SystemExit("La recuperación exige identificar al único administrador activo.")
        issued = issue_code(db, user, "RESTABLECIMIENTO")
        record_event(db, None, user.id, "RESTABLECIMIENTO_EMERGENCIA_CLI")
        db.commit()
    print(f"Código de restablecimiento: {issued['codigo']}\nVálido hasta: {issued['expira_en'].isoformat()}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--recuperar", action="store_true", help="Recuperar el único administrador activo")
    args = parser.parse_args()
    if args.recuperar:
        recover()
    else:
        main()
