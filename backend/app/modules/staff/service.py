"""Gestión transaccional del personal con identidad y credenciales compartidas."""

from contextlib import contextmanager
from uuid import uuid4

from fastapi import HTTPException
from sqlalchemy import case, func, or_, select, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.roles import RoleID, catalog_role_active
from app.modules.administracion.common import reserve_code
from app.modules.auth.audit import record_event
from app.modules.auth.credentials import invalidate_codes, issue_code
from app.modules.branches.model import Branch
from app.modules.employees.model import Employee
from app.modules.users.model import User
from app.modules.staff.schemas import Account


def state(user):
    if user.activo:
        return "ACTIVO"
    return "PENDIENTE_ACTIVACION" if user.password_hash is None else "SUSPENDIDO"


def public_account(user, employee):
    return Account(
        usuario_id=user.id,
        rol=RoleID(user.rol_id).name,
        estado=state(user),
        username=user.username,
        nombre=user.nombre,
        apellido=user.apellido,
        email=user.email,
        telefono=user.telefono,
        empleado_id=employee.id if employee else None,
        numero_empleado=employee.numero_empleado if employee else None,
        sucursal_id=employee.sucursal_id if employee else None,
        puesto=employee.puesto if employee else None,
    ).model_dump()


@contextmanager
def write_transaction(db: Session, actor: User, role: RoleID):
    """Revalida al actor después de serializar las escrituras entre administradores."""
    version = actor.session_version
    try:
        if role == RoleID.ADMINISTRADOR and db.get_bind().dialect.name == "postgresql":
            # Un único orden de adquisición para dos administradores que actúan entre sí.
            db.execute(text("SELECT pg_advisory_xact_lock(18765249, 1)"))
        current = db.scalar(
            select(User)
            .where(User.id == actor.id)
            .with_for_update(read=True)
            .execution_options(populate_existing=True)
        )
        if (
            current is None
            or not current.activo
            or current.rol_id != RoleID.ADMINISTRADOR
            or current.session_version != version
            or catalog_role_active(db, RoleID.ADMINISTRADOR, lock=True) is not True
        ):
            raise HTTPException(403, "Se requiere una sesión administrativa vigente")
        yield
        db.commit()
    except IntegrityError as exc:
        db.rollback()
        raise HTTPException(
            409,
            "La identidad o asignación entra en conflicto con un registro existente",
        ) from exc
    except Exception:
        db.rollback()
        raise


def require_branch(db, branch_id):
    active = db.scalar(
        select(Branch.activo).where(Branch.id == branch_id).with_for_update(read=True)
    )
    if active is not True:
        raise HTTPException(422, "Se requiere una sucursal habilitada")


def create_employee(db, user, data):
    if db.get_bind().dialect.name == "postgresql":
        identifier, code = reserve_code(db, employee=True)
        db.execute(
            text("""
            INSERT INTO public.empleados (id,usuario_id,sucursal_id,numero_empleado,puesto,activo)
            OVERRIDING SYSTEM VALUE VALUES (:id,:uid,:branch,:code,:position,false)
        """),
            dict(
                id=identifier,
                uid=user.id,
                branch=data.sucursal_id,
                code=code,
                position=data.puesto,
            ),
        )
        return db.get(Employee, identifier)
    # SQLite no tiene secuencias. La clave temporal sólo vive dentro de esta transacción.
    employee = Employee(
        usuario_id=user.id,
        sucursal_id=data.sucursal_id,
        puesto=data.puesto,
        numero_empleado=uuid4().hex[:30],
        activo=False,
    )
    db.add(employee)
    db.flush()
    employee.numero_empleado = f"EMP-{employee.id:05d}"
    db.flush()
    return employee


def generate(db, actor, user, employee, purpose):
    credential = issue_code(db, user, purpose)
    record_event(db, actor.id, user.id, f"CODIGO_{purpose}")
    key = "activacion" if purpose == "ACTIVACION" else "restablecimiento"
    return {**public_account(user, employee), key: credential}


def create(db, actor, role, data):
    with write_transaction(db, actor, role):
        if catalog_role_active(db, role, lock=True) is not True:
            raise HTTPException(409, "El rol solicitado está inactivo")
        if role == RoleID.EMPLEADO:
            require_branch(db, data.sucursal_id)
        user = User(
            **data.model_dump(exclude={"sucursal_id", "puesto"}),
            rol_id=role,
            activo=False,
            password_hash=None,
        )
        db.add(user)
        db.flush()
        employee = create_employee(db, user, data) if role == RoleID.EMPLEADO else None
        record_event(db, actor.id, user.id, f"ALTA_{role.name}")
        return generate(db, actor, user, employee, "ACTIVACION")


def staff_query(role):
    query = select(User, Employee)
    # Un administrador puede tener una asignación histórica; no se usa para limitar su rol.
    if role == RoleID.EMPLEADO:
        query = query.join(Employee, Employee.usuario_id == User.id)
    else:
        query = query.outerjoin(Employee, Employee.usuario_id == User.id)
    return query.where(User.rol_id == role)


def list_accounts(db, role, busqueda, estado, sucursal_id, offset, limit):
    query = staff_query(role)
    if busqueda:
        columns = [User.nombre, User.apellido, User.username]
        if role == RoleID.EMPLEADO:
            columns.append(Employee.numero_empleado)
        query = query.where(
            or_(*(col.icontains(busqueda.strip(), autoescape=True) for col in columns))
        )
    if estado:
        expr = case(
            (User.activo.is_(True), "ACTIVO"),
            (User.password_hash.is_(None), "PENDIENTE_ACTIVACION"),
            else_="SUSPENDIDO",
        )
        query = query.where(expr == estado)
    if sucursal_id is not None:
        query = query.where(Employee.sucursal_id == sucursal_id)
    total = db.scalar(select(func.count()).select_from(query.subquery()))
    records = db.execute(query.order_by(User.id).offset(offset).limit(limit))
    return {
        "total": total,
        "items": [public_account(user, emp) for user, emp in records],
    }


def get_account(db, role, identifier, *, lock=False):
    condition = (
        Employee.id == identifier if role == RoleID.EMPLEADO else User.id == identifier
    )
    query = staff_query(role).where(condition)
    if lock:
        query = query.with_for_update(of=User).execution_options(populate_existing=True)
    row = db.execute(query).one_or_none()
    if row is None:
        raise HTTPException(404, "Cuenta no encontrada")
    if lock and row[1] is not None:
        employee = db.scalar(
            select(Employee)
            .where(Employee.id == row[1].id)
            .with_for_update()
            .execution_options(populate_existing=True)
        )
        return row[0], employee
    return row


def patch(db, actor, role, identifier, data):
    with write_transaction(db, actor, role):
        user, employee = get_account(db, role, identifier, lock=True)
        changes = data.model_dump(exclude_unset=True)
        if "sucursal_id" in changes:
            branch = changes.pop("sucursal_id")
            require_branch(db, branch)
            if employee.sucursal_id != branch:
                employee.sucursal_id = branch
                user.session_version += 1
                record_event(db, actor.id, user.id, "CAMBIO_SUCURSAL")
        if "puesto" in changes:
            employee.puesto = changes.pop("puesto")
        if "email" in changes and changes["email"] is None and user.username is None:
            raise HTTPException(422, "La cuenta requiere un identificador de acceso")
        for field, value in changes.items():
            setattr(user, field, value)
        record_event(db, actor.id, user.id, "EDICION_PERSONAL")
        return public_account(user, employee)


def change_access(db, actor, role, identifier, action):
    with write_transaction(db, actor, role):
        user, employee = get_account(db, role, identifier, lock=True)
        current = state(user)
        if actor.id == user.id and action in {"suspender", "restablecer-acceso"}:
            raise HTTPException(409, "Esta operación requiere otro administrador")
        if action == "codigo-activacion":
            if current != "PENDIENTE_ACTIVACION":
                raise HTTPException(409, "La cuenta no está pendiente de activación")
            return generate(db, actor, user, employee, "ACTIVACION")
        if action == "restablecer-acceso":
            if current != "ACTIVO":
                raise HTTPException(409, "Sólo se permite recuperar una cuenta activa")
            return generate(db, actor, user, employee, "RESTABLECIMIENTO")
        if action == "suspender":
            if current != "ACTIVO":
                raise HTTPException(409, "Sólo se permite suspender una cuenta activa")
            if role == RoleID.ADMINISTRADOR:
                others = db.scalar(
                    select(User.id)
                    .where(
                        User.rol_id == RoleID.ADMINISTRADOR,
                        User.activo.is_(True),
                        User.password_hash.is_not(None),
                        User.id != user.id,
                    )
                    .limit(1)
                )
                if others is None:
                    raise HTTPException(
                        409, "No se puede suspender al último administrador activo"
                    )
            user.activo = False
        elif action == "reactivar":
            if current != "SUSPENDIDO":
                raise HTTPException(
                    409, "Se requiere una cuenta suspendida con contraseña establecida"
                )
            if role == RoleID.EMPLEADO:
                require_branch(db, employee.sucursal_id)
            user.activo = True
        elif action != "revocar-sesiones":
            raise ValueError("Operación de personal desconocida")
        if action != "revocar-sesiones":
            invalidate_codes(db, user)
            if role == RoleID.EMPLEADO:
                employee.activo = user.activo
        user.session_version += 1
        record_event(db, actor.id, user.id, action.replace("-", "_").upper())
        return public_account(user, employee)
