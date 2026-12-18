# Limitaciones y Brechas Auditadas del Backend V3.2

| Área | Estado real en FastAPI V3.2 | Impacto en Flutter V1.0 |
|---|---|---|
| Google Sign-In | No existe endpoint ni verificación OAuth/OIDC | Botón omitido en producción |
| Verificación de correo para clientes | `/auth/activar-cuenta` restringido a `ADMINISTRADOR` y `EMPLEADO` | No se simula; cuenta cliente activa al registrarse |
| Recuperación pública de contraseña | `/auth/restablecer-contrasena` restringido a staff; sin proveedor de correo público verificado | Pantalla informativa sin simulación |
| Catálogo público para invitados | `/sucursales`, `/categorias`, `/productos` y `/movil/sucursales/{id}/catalogo` requieren JWT | "Continuar como invitado" explica requisito de cuenta |
| Pago con tarjeta / Mercado Pago | Sin adquirente, tokenización ni webhooks | Solo SPEI y pago contra entrega |
| Enrutamiento OSRM | Devuelve HTTP 503 si no hay instancia OSRM configurada | Fallback automático a recogida en sucursal |
| Facturación CFDI | `/facturas` registra solicitud `PENDIENTE`; sin timbrado PAC | Tickets marcados explícitamente como no CFDI |
| Notificaciones push / GPS / ETA | No implementados en backend | Eventos locales + actualización manual; interfaz `PushNotificationService` lista |
| Favoritos remotos | Sin endpoint en backend | Favoritos locales aislados por cuenta |
| Eliminación de cuenta cliente | Sin endpoint de autoeliminación | Documentado como requisito previo para tiendas |
