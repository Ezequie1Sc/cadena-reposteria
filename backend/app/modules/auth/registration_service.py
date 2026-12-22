"""Lógica de negocio para el registro público de clientes."""

from fastapi import HTTPException, status
from app.core.roles import RoleID, catalog_role_active
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.security import hash_password
from app.modules.auth.registration_schemas import (
    CustomerRegistrationRequest,
    CustomerRegistrationResponse,
)
from app.modules.users.repository import user_repository


CUSTOMER_ROLE_ID = RoleID.CLIENTE


class CustomerRegistrationService:
    """Gestiona el registro público de cuentas de clientes."""

    @staticmethod
    def _validate_customer_role(db: Session) -> None:
        """Comprueba que el rol Cliente exista y esté activo."""

        role_active = catalog_role_active(db, CUSTOMER_ROLE_ID, lock=True)

        if role_active is not True:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="El registro de clientes no está disponible",
            )

    @staticmethod
    def _validate_unique_email(
        db: Session,
        email: str,
    ) -> None:
        """Impide registrar un correo utilizado por otra cuenta."""

        existing_user = user_repository.get_by_email(
            db,
            email,
        )

        if existing_user is not None:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Ya existe un usuario con este correo electrónico",
            )

    def register_customer(
        self,
        db: Session,
        data: CustomerRegistrationRequest,
    ) -> CustomerRegistrationResponse:
        """Registra un usuario con el rol Cliente."""

        try:
            self._validate_customer_role(db)

            normalized_email = str(data.email).strip().lower()

            from app.core.config import settings
            from app.modules.auth.customer_codes import consume_proof

            if settings.app_env == "staging" or (settings.app_env != "production" and data.verificacion is not None):
                consume_proof(db, normalized_email, data.verificacion)
            self._validate_unique_email(
                db,
                normalized_email,
            )

            password_hash = hash_password(data.password)

            user = user_repository.create(
                db=db,
                rol_id=CUSTOMER_ROLE_ID,
                nombre=data.nombre,
                apellido=data.apellido,
                email=normalized_email,
                telefono=data.telefono,
                password_hash=password_hash,
            )

            from app.modules.customers.model import Customer

            db.add(
                Customer(
                    usuario_id=user.id,
                    nombre=user.nombre,
                    apellido=user.apellido,
                    email=user.email,
                    telefono=user.telefono,
                    activo=True,
                )
            )
            db.commit()
            db.refresh(user)

            return CustomerRegistrationResponse.model_validate(user)

        except IntegrityError as exc:
            db.rollback()

            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="No se pudo registrar el usuario por un conflicto de datos",
            ) from exc

        except Exception:
            db.rollback()
            raise


customer_registration_service = CustomerRegistrationService()
