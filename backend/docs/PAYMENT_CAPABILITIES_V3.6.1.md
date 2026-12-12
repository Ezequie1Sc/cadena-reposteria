# Capacidades de checkout

GET /movil/pagos/capacidades requiere sesión de cliente. pagos_nativos exige el permiso de Orders, Public Key, Access Token, vendedor, aplicación y firma nativa independiente. tarjetas_guardadas requiere su propio permiso, ambas credenciales y las identidades de comercio y aplicación. Ambos requieren homologación explícita en entorno aislado. Los POST aplican las mismas dependencias.

public_key es nula cuando ambas capacidades están apagadas. marcas anuncia visa y master con pagos nativos activos para la prueba inicial. El SDK debe resolver el método del usuario. autenticacion_adicional permanece NO_DISPONIBLE. checkout_pro refleja MERCADO_PAGO_ENABLED.
