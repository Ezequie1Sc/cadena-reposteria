"""Lógica de negocio para la administración de usuarios."""

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.roles import RoleID, catalog_role_active
from app.core.security import hash_password
from app.modules.auth.audit import record_event
from app.modules.users.model import User
from app.modules.users.repository import user_repository
from app.modules.users.schemas import (
    UserCreate,
    UserResponse,
    UserUpdate,
)


ADMIN_ROLE_ID = RoleID.ADMINISTRADOR


class UserService:
    """Servicio de operaciones y validaciones de usuarios."""

    @staticmethod
    def _response(user: User) -> UserResponse:
        """Convierte un usuario al esquema público."""
        return UserResponse.model_validate(user)

    @staticmethod
    def _validate_required_fields(changes: dict) -> None:
        """Impide asignar valores nulos a campos obligatorios."""

        required_fields = {
            "rol_id",
            "nombre",
            "apellido",
            "email",
        }

        if any(
            field in changes and changes[field] is None
            for field in required_fields
        ):
            raise HTTPException(
                status_code=422,
                detail="Los campos obligatorios no pueden ser nulos",
            )

    @staticmethod
    def _validate_role(db: Session, rol_id: int) -> None:
        """Comprueba que el rol exista y esté activo."""

        active = catalog_role_active(db, rol_id, lock=True)
        if active is None:
            raise HTTPException(
                status_code=422,
                detail="El rol indicado no existe",
            )

        if active is not True:
            raise HTTPException(
                status_code=422,
                detail="No se puede asignar un rol inactivo",
            )

    @staticmethod
    def _validate_unique_email(
        db: Session,
        email: str,
        exclude_user_id: int | None = None,
    ) -> None:
        """Evita registrar correos electrónicos duplicados."""

        existing = user_repository.get_by_email(
            db,
            email,
        )

        if (
            existing is not None
            and existing.id != exclude_user_id
        ):
            raise HTTPException(
                status_code=409,
                detail="Ya existe un usuario con este correo electrónico",
            )

    @staticmethod
    def _validate_admin_actor(
        db: Session,
        actor_id: int,
    ) -> None:
        """
        Verifica que el actor exista y sea un administrador activo.

        Protege las llamadas internas al servicio,
        independientemente de la autorización HTTP.
        """

        if (
            isinstance(actor_id, bool)
            or not isinstance(actor_id, int)
            or actor_id <= 0
        ):
            raise HTTPException(
                status_code=403,
                detail="Se requiere un administrador autenticado",
            )

        actor = db.scalar(
            select(User).where(User.id == actor_id)
            .with_for_update(read=True).execution_options(populate_existing=True)
        )

        if (
            actor is None
            or not actor.activo
            or actor.rol_id != ADMIN_ROLE_ID
        ):
            raise HTTPException(
                status_code=403,
                detail="El usuario no tiene permisos administrativos",
            )

        if catalog_role_active(db, ADMIN_ROLE_ID, lock=True) is not True:
            raise HTTPException(
                status_code=403,
                detail="El rol Administrador está inactivo",
            )

    @staticmethod
    def _customer_for_update(db: Session, user_id: int) -> User:
        query = select(User).where(User.id == user_id).with_for_update()
        user = db.scalar(query.execution_options(populate_existing=True))
        if user is None:
            raise HTTPException(404, "Usuario no encontrado")
        if user.rol_id != RoleID.CLIENTE:
            raise HTTPException(403, "Gestiona el personal desde su módulo de administración")
        return user

    def get_users(
        self,
        db: Session,
        *,
        busqueda: str | None = None,
        rol_id: int | None = None,
        solo_activos: bool | None = True,
        page: int = 1,
        page_size: int = 20,
    ) -> dict:
        """Obtiene usuarios con filtros y paginación."""

        if page < 1:
            raise HTTPException(
                status_code=422,
                detail="La página debe ser mayor o igual a 1",
            )

        if not 1 <= page_size <= 100:
            raise HTTPException(
                status_code=422,
                detail="El tamaño de página debe estar entre 1 y 100",
            )

        if rol_id is not None and rol_id <= 0:
            raise HTTPException(
                status_code=422,
                detail="El identificador del rol debe ser positivo",
            )

        skip = (page - 1) * page_size

        users = user_repository.get_all(
            db=db,
            busqueda=busqueda,
            rol_id=rol_id,
            solo_activos=solo_activos,
            skip=skip,
            limit=page_size,
        )

        total = user_repository.count(
            db=db,
            busqueda=busqueda,
            rol_id=rol_id,
            solo_activos=solo_activos,
        )

        return {
            "items": [
                self._response(user)
                for user in users
            ],
            "total": total,
            "page": page,
            "page_size": page_size,
        }

    def get_user_by_id(
        self,
        db: Session,
        user_id: int,
    ) -> UserResponse:
        """Obtiene un usuario por identificador."""

        user = user_repository.get_by_id(
            db,
            user_id,
        )

        if user is None:
            raise HTTPException(
                status_code=404,
                detail="Usuario no encontrado",
            )

        return self._response(user)

    def create_user(
        self,
        db: Session,
        data: UserCreate,
        *,
        actor_id: int,
    ) -> UserResponse:
        """Registra un usuario mediante un administrador autorizado."""

        try:
            self._validate_admin_actor(
                db,
                actor_id,
            )

            self._validate_role(
                db,
                data.rol_id,
            )

            if data.rol_id != RoleID.CLIENTE:
                raise HTTPException(403, "Las cuentas de personal requieren activación")

            self._validate_unique_email(
                db,
                data.email,
            )

            password_hash = hash_password(
                data.password
            )

            user = user_repository.create(
                db=db,
                rol_id=data.rol_id,
                nombre=data.nombre,
                apellido=data.apellido,
                email=data.email,
                telefono=data.telefono,
                password_hash=password_hash,
            )

            record_event(db, actor_id, user.id, "ALTA_CLIENTE")
            db.commit()
            db.refresh(user)

            return self._response(user)

        except IntegrityError as exc:
            db.rollback()

            raise HTTPException(
                status_code=409,
                detail=(
                    "No se pudo registrar el usuario "
                    "por un conflicto de datos"
                ),
            ) from exc

        except Exception:
            db.rollback()
            raise

    def update_user(
        self,
        db: Session,
        user_id: int,
        data: UserUpdate,
        *,
        actor_id: int,
    ) -> UserResponse:
        """Actualiza usuarios respetando las reglas administrativas."""

        try:
            self._validate_admin_actor(
                db,
                actor_id,
            )

            changes = data.model_dump(
                exclude_unset=True
            )

            self._validate_required_fields(
                changes
            )

            user = self._customer_for_update(db, user_id)
            if "rol_id" in changes and changes.pop("rol_id") != RoleID.CLIENTE:
                raise HTTPException(403, "El rol de la cuenta es inmutable")

            if "email" in changes:
                self._validate_unique_email(
                    db,
                    changes["email"],
                    exclude_user_id=user_id,
                )

            if "password" in changes:
                password = changes.pop(
                    "password"
                )

                if password is None:
                    raise HTTPException(
                        status_code=422,
                        detail="La contraseña no puede ser nula",
                    )

                user.session_version += 1
                changes["password_hash"] = hash_password(
                    password
                )

            user = user_repository.update(
                db=db,
                user=user,
                changes=changes,
            )

            record_event(db, actor_id, user.id, "EDICION_CLIENTE")
            db.commit()
            db.refresh(user)

            return self._response(user)

        except IntegrityError as exc:
            db.rollback()

            raise HTTPException(
                status_code=409,
                detail=(
                    "No se pudo actualizar el usuario "
                    "por un conflicto de datos"
                ),
            ) from exc

        except Exception:
            db.rollback()
            raise

    def deactivate_user(
        self,
        db: Session,
        user_id: int,
        *,
        actor_id: int,
    ) -> UserResponse:
        """Desactiva usuarios sin comprometer el acceso administrativo."""

        try:
            self._validate_admin_actor(
                db,
                actor_id,
            )

            if user_id == actor_id:
                raise HTTPException(
                    status_code=403,
                    detail=(
                        "No puedes desactivar "
                        "tu propia cuenta"
                    ),
                )

            user = self._customer_for_update(db, user_id)
            if user.activo:
                user.session_version += 1
                user = user_repository.deactivate(
                    db,
                    user,
                )

                record_event(db, actor_id, user.id, "SUSPENSION_CLIENTE")
                db.commit()
                db.refresh(user)

            return self._response(user)

        except IntegrityError as exc:
            db.rollback()

            raise HTTPException(
                status_code=409,
                detail="No se pudo desactivar el usuario",
            ) from exc

        except Exception:
            db.rollback()
            raise

    def reactivate_user(
        self,
        db: Session,
        user_id: int,
        *,
        actor_id: int,
    ) -> UserResponse:
        """Reactiva un usuario mediante un administrador autorizado."""

        try:
            self._validate_admin_actor(
                db,
                actor_id,
            )

            user = self._customer_for_update(db, user_id)

            if not user.activo:
                self._validate_role(
                    db,
                    user.rol_id,
                )

                user = user_repository.reactivate(
                    db,
                    user,
                )

                record_event(db, actor_id, user.id, "REACTIVACION_CLIENTE")
                db.commit()
                db.refresh(user)

            return self._response(user)

        except IntegrityError as exc:
            db.rollback()

            raise HTTPException(
                status_code=409,
                detail="No se pudo reactivar el usuario",
            ) from exc

        except Exception:
            db.rollback()
            raise


user_service = UserService()