# Requisitos de Privacidad (Google Play & Apple App Store)

## Datos tratados por la aplicación
- **Identidad y contacto**: Nombre, apellido, correo electrónico y teléfono (opcional), transmitidos por HTTPS a FastAPI V3.4.
- **Direcciones de entrega**: Domicilio y coordenadas introducidas por el usuario para cotización y entrega.
- **Actividad comercial**: Pedidos, referencias de pago SPEI y tickets comerciales.
- **Almacenamiento local**: Token JWT cifrado (`FlutterSecureStorage`); preferencias de tema, sucursal, carrito y favoritos locales aislados por cuenta (`SharedPreferences`).

El diario de compra guarda en almacenamiento seguro referencias de pedido, cotización, intento y claves de idempotencia por cuenta y servidor. La captura de tarjetas ocurre en el checkout alojado de Mercado Pago. Al mostrar el mapa, OpenFreeMap recibe las solicitudes de cartografía del área visible. La búsqueda de domicilio y la consulta de la dirección del marcador utilizan el geocodificador del sistema operativo.

## Permisos y seguimiento
- **Permisos Android**: `INTERNET`, `ACCESS_NETWORK_STATE` y ubicación aproximada o precisa en primer plano cuando el cliente utiliza «Usar mi ubicación». No se solicita ubicación en segundo plano, cámara, contactos ni notificaciones sin soporte real.
- **Analítica y publicidad**: Ningún SDK de terceros de analítica o seguimiento está incluido.

## Bloqueos a resolver antes de publicar en tiendas
1. Publicar URL oficial del Aviso de Privacidad integral y Términos y Condiciones.
2. Implementar flujo real de eliminación de cuenta en el backend (requerido por Google Play Data Safety y Apple App Store Review Guidelines 5.1.1(v)).
