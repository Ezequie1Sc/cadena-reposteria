"""Migración desde la revisión de incorporación en una base exclusiva y efímera."""

import importlib.util
import os
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from threading import Barrier
from uuid import uuid4

import pytest
from alembic.migration import MigrationContext
from alembic.operations import Operations
from sqlalchemy import create_engine
from sqlalchemy.engine import make_url
from sqlalchemy.exc import IntegrityError


def apply_revision(connection, revision):
    path = next((Path(__file__).resolve().parents[2] / "alembic/versions").glob(revision + "_*.py"))
    spec = importlib.util.spec_from_file_location("revision", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    with Operations.context(MigrationContext.configure(connection)):
        module.upgrade()


@pytest.fixture(scope="module")
def migrated():
    if os.getenv("RUN_POSTGRES_INTEGRATION_TESTS") != "1" or not os.getenv("TEST_DATABASE_URL"):
        pytest.skip("Requiere una instancia local desechable de PostgreSQL")
    url = make_url(os.environ["TEST_DATABASE_URL"])
    assert url.host in {"127.0.0.1","localhost","::1"} and url.database=="reposteria_audit_test"
    name = "auth_migration_" + uuid4().hex
    control = create_engine(url, isolation_level="AUTOCOMMIT")
    with control.connect() as c:
        c.exec_driver_sql(f"CREATE DATABASE {name}")
    engine = create_engine(url.set(database=name))
    try:
        with engine.begin() as c:
            # Subconjunto de las tablas anteriores a d209 que utilizan ambas revisiones.
            c.exec_driver_sql("""
                CREATE TABLE roles(id integer PRIMARY KEY, nombre text, activo boolean DEFAULT true);
                CREATE TABLE usuarios(id bigint PRIMARY KEY, rol_id integer REFERENCES roles,
                    nombre text, email text UNIQUE NOT NULL, password_hash text NOT NULL,
                    activo boolean NOT NULL DEFAULT true);
                CREATE TABLE sucursales(id bigint PRIMARY KEY);
                CREATE TABLE empleados(id bigint PRIMARY KEY, usuario_id bigint UNIQUE REFERENCES usuarios,
                    sucursal_id bigint REFERENCES sucursales, numero_empleado text UNIQUE, activo boolean);
                CREATE TABLE productos(id bigint PRIMARY KEY);
                CREATE TABLE producto_imagenes(id bigint PRIMARY KEY, producto_id bigint REFERENCES productos,
                    es_principal boolean);
                CREATE TABLE movimientos_inventario(id bigint PRIMARY KEY);
                CREATE TABLE ventas(id bigint PRIMARY KEY, empleado_id bigint REFERENCES empleados);
                ALTER TABLE usuarios ENABLE ROW LEVEL SECURITY;
                INSERT INTO roles(id,nombre) VALUES(1,'Administrador'),(2,'Empleado'),(3,'Cliente');
                INSERT INTO usuarios(id,rol_id,email,password_hash,activo) VALUES
                  (1,1,'a@test.invalid','hash-admin',true),(2,2,'e@test.invalid','hash-emp',true),
                  (3,3,'c@test.invalid','hash-cliente',true),(4,2,'x@test.invalid','!pendiente',false),
                  (5,2,'y@test.invalid','hash-rechazado',false);
                INSERT INTO sucursales VALUES (10);
                INSERT INTO empleados VALUES(11,2,10,'E1',true),(12,4,10,'E2',false),(13,5,10,'E3',false);
                INSERT INTO ventas VALUES(100,11)
            """)
            apply_revision(c, "d209ec761501")
            c.exec_driver_sql("""
                INSERT INTO gestion_interna.expediente(empleado_id,email,estado,token_hash) VALUES
                    (11,'e@test.invalid','APROBADO',NULL),(12,'x@test.invalid','INVITADO','legacy'),
                    (13,'y@test.invalid','RECHAZADO',NULL);
                INSERT INTO gestion_interna.correo(clave,empleado_id,tipo,contenido)
                VALUES ('00000000-0000-0000-0000-000000000001',12,'invitacion','antiguo');
                INSERT INTO gestion_interna.lote(actor_id,huella,filas,estado)
                VALUES (1,'previo','[]','CONFIRMADO');
                GRANT SELECT(password_hash),UPDATE(email) ON usuarios TO PUBLIC;
                GRANT UPDATE(sucursal_id) ON empleados TO PUBLIC;
                GRANT SELECT ON sucursales TO PUBLIC;
                ALTER TABLE usuarios ADD COLUMN username varchar(50);
                UPDATE usuarios SET username='admin-1' WHERE id=3;
                UPDATE usuarios SET username='  CAJA.01  ' WHERE id=2;
                UPDATE usuarios SET username='caja.01' WHERE id=5
            """)
            apply_revision(c,"ca41d72b8610")
        yield engine
    finally:
        engine.dispose()
        with control.connect() as c:
            c.exec_driver_sql(f"DROP DATABASE {name}")
        control.dispose()


def test_conserva_historial_y_estado(migrated):
    with migrated.begin() as c:
        assert c.exec_driver_sql("SELECT username,password_hash,activo FROM usuarios WHERE id=1").one() == (
            "admin-1-1","hash-admin",True)
        assert c.exec_driver_sql("SELECT username,password_hash FROM usuarios WHERE id=3").one() == (
            "admin-1","hash-cliente")
        assert c.exec_driver_sql("SELECT id,username FROM usuarios WHERE id IN (2,5) ORDER BY id").all() == [
            (2,"caja.01-1"),(5,"caja.01")]
        assert c.exec_driver_sql("SELECT id,activo,password_hash FROM usuarios WHERE id IN (4,5) ORDER BY id").all() == [
            (4,False,None),(5,False,"hash-rechazado")]
        assert c.exec_driver_sql("SELECT usuario_id FROM empleados JOIN ventas ON empleado_id=empleados.id").scalar_one()==2
        assert c.exec_driver_sql("SELECT count(*) FROM gestion_interna.expediente WHERE token_hash IS NOT NULL").scalar_one()==0
        assert c.exec_driver_sql("SELECT relrowsecurity FROM pg_class WHERE oid='public.usuarios'::regclass").scalar_one()


def test_retira_trabajos_pendientes_y_privilegios_directos(migrated):
    with migrated.connect() as c:
        assert c.exec_driver_sql("SELECT estado, contenido FROM gestion_interna.correo").one() == ("CANCELADO", None)
        assert c.exec_driver_sql("SELECT estado FROM gestion_interna.lote").scalar_one() == "CANCELADO"
        public_column_grants = c.exec_driver_sql("""
            SELECT count(*) FROM pg_attribute a, LATERAL aclexplode(a.attacl) p
            WHERE a.attrelid IN ('public.usuarios'::regclass,'public.empleados'::regclass)
              AND p.grantee=0
        """).scalar_one()
        assert public_column_grants == 0
        assert c.exec_driver_sql("""
            SELECT count(*) FROM pg_class t, LATERAL aclexplode(t.relacl) p
            WHERE t.oid='public.sucursales'::regclass AND p.grantee=0 AND p.privilege_type='SELECT'
        """).scalar_one() == 1


@pytest.mark.parametrize("sql",[
    "UPDATE usuarios SET username='Admin-1' WHERE id=1",
    "UPDATE usuarios SET username='admin-1' WHERE id=1",
    "UPDATE usuarios SET email=NULL WHERE id=3",
    "UPDATE usuarios SET activo=false WHERE id=1",
    "UPDATE usuarios SET rol_id=3 WHERE id=1",
    "DELETE FROM usuarios WHERE id=1",
    "UPDATE empleados SET numero_empleado='CAMBIO' WHERE id=11",
    "UPDATE usuarios SET activo=true WHERE id=4",
])
def test_restricciones_de_datos(migrated,sql):
    with pytest.raises(IntegrityError), migrated.begin() as c:
        c.exec_driver_sql(sql)


def test_activacion_sin_expediente(migrated):
    with migrated.connect() as c:
        c.exec_driver_sql("""
          INSERT INTO usuarios(id,rol_id,username,activo) VALUES (50,2,'caja-50',false);
          INSERT INTO empleados VALUES(50,50,10,'E50',false);
          UPDATE usuarios SET password_hash='hash-establecido',activo=true WHERE id=50;
          UPDATE empleados SET activo=true WHERE id=50
        """)
        assert c.exec_driver_sql("SELECT e.activo AND u.activo FROM empleados e JOIN usuarios u ON u.id=e.usuario_id WHERE e.id=50").scalar_one()
        c.rollback()


def test_bajas_administrativas_concurrentes(migrated):
    with migrated.begin() as c:
        c.exec_driver_sql("INSERT INTO usuarios(id,rol_id,username,password_hash,activo) VALUES (90,1,'admin-90','hash-admin-dos',true)")
    barrier = Barrier(2)

    def suspend(uid):
        try:
            with migrated.begin() as c:
                barrier.wait(timeout=10)
                c.exec_driver_sql("UPDATE usuarios SET activo=false WHERE id=%s",(uid,))
            return True
        except IntegrityError:
            return False

    try:
        with ThreadPoolExecutor(max_workers=2) as executor:
            assert sorted(executor.map(suspend,[1,90])) == [False,True]
        with migrated.begin() as c:
            assert c.exec_driver_sql("SELECT count(*) FROM usuarios WHERE rol_id=1 AND activo").scalar_one()==1
    finally:
        with migrated.begin() as c:
            c.exec_driver_sql("UPDATE usuarios SET activo=true WHERE id=1")
            c.exec_driver_sql("DELETE FROM usuarios WHERE id=90")
