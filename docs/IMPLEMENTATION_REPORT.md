# Reporte de Implementación — DulceGestión Mobile V1.0

El checkout, los pagos y la selección de domicilio tienen una revisión posterior. [Informe del flujo comercial V3](COMMERCIAL_FLOW_V3_REPORT.md)

## Resumen ejecutivo
Se auditó el código fuente real de **FastAPI V3.2** (120 rutas OpenAPI, revisión Alembic `d32000100001`), el documento oficial del Proyecto Dual ITESCAM y las 10 referencias visuales aprobadas junto con `INSTRUCCIONES-GEMINI.md`.

## Discrepancias detectadas entre diseño/documentación y código fuente real
1. **Longitud mínima de contraseña (`app/modules/auth/identity.py`)**: El validador real `NewPassword` exige **15 a 128 caracteres**, mínimo 3 caracteres distintos y rechaza contraseñas comunes. Los formularios de registro y cambio de contraseña implementan esta regla exacta.
2. **Verificación de correo y restablecimiento (`/auth/activar-cuenta`, `/auth/restablecer-contrasena`)**: En `app/modules/auth/credentials.py`, ambos endpoints restringen explícitamente su uso a `RoleID.ADMINISTRADOR` y `RoleID.EMPLEADO`. No se simulan para clientes.
3. **Catálogo público vs. autenticado**: Todos los endpoints de catálogo (`/sucursales`, `/categorias`, `/productos`, `/movil/sucursales/{id}/catalogo`) requieren autenticación JWT (`CurrentUser`/`ClientUser`). La opción "Continuar como invitado" informa transparentemente este requisito en lugar de mostrar datos ficticios.
4. **Métodos de pago en `/movil/cotizaciones` (`app/modules/mobile/schemas.py`)**: `RECOGIDA` exige `sucursal_id` y `metodo == "SPEI"`; `DOMICILIO` exige `domicilio_id` y permite `SPEI` o `CONTRA_ENTREGA`. No existe pasarela de tarjeta bancaria; se omitió la tarjeta ficticia del checkout.
5. **Códigos promocionales y Google Sign-In**: No existen en el backend; se omitieron sin funcionalidad simulada.

## Estado de verificación
- Auditoría estática de imports y sintaxis en el entorno generador: ejecutada y superada.
- Compilación y ejecución de `flutter analyze` / `flutter test`: **pendiente de ejecutar en estación local** con Flutter SDK instalado (el entorno remoto no cuenta con SDK de Flutter ni internet).
