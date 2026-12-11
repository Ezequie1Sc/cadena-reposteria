# Decisión de producto para México

DulceGestión conserva el flujo alojado y añade un adaptador para Checkout API vía Orders. Cada intento guarda el producto en PostgreSQL. Las filas históricas adquieren el valor CHECKOUT_PRO. Su comprobación financiera sigue exigiendo processing_mode manual. El nuevo adaptador exige automatic, país MEX, moneda MXN, vendedor y aplicación coincidentes. Ambos cotejan importe y referencia antes del cumplimiento comercial.

Customers y Cards administran la cartera del comprador. La vinculación procede de la creación realizada para una sesión autenticada. La búsqueda por correo no acredita pertenencia. Las referencias de Payments históricas conservan el tratamiento V3.5.1. La fecha de revisión documental fue el 10 de diciembre de 2026.
