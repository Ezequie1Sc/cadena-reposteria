> Para la candidata 3.6.3 consultar [la guía vigente](docs/FINANCIAL_RECOVERY_CONTRACT_V3.6.3.md). El contenido anterior se conserva como referencia histórica.

# Contrato HTTP de DulceGestión 3.2

Catálogo generado desde la aplicación con el módulo administrativo habilitado. El esquema completo de campos, formatos y respuestas está en docs/openapi.json. Las guías Angular, Flutter y POS contienen cuerpos JSON y secuencias de llamadas.

## Contratos que requieren atención

El alta y la regeneración del código devuelven Activation. El restablecimiento administrativo devuelve Recovery. El empleado consume el código con su username. La baja es independiente de la suspensión. Los clientes se registran mediante /auth/register. Para rutas privadas envía Authorization: Bearer seguido del token.

La configuración de reparto requiere administrador. La preparación de pedidos requiere gestionar_pedidos y la actuación como repartidor requiere repartir y una entrega asignada. Los permisos vender y operar_caja corresponden al mostrador.

Ejemplo de confirmación móvil: POST /movil/checkout, encabezado Idempotency-Key: movil-compra-0001, cuerpo {"cotizacion_id":1}. La respuesta 201 contiene {"pedido_id":1}. Un conflicto 409 exige revisar la oferta. Si falla el enrutamiento durante la cotización a domicilio, la aplicación puede ofrecer recogida tras el 503.


## Operaciones de V3.2

| Método | Ruta | Cuerpo | Respuesta principal |
|---|---|---|---|
| GET | `/` | — | 200 · — |
| GET | `/administracion/beneficios` | — | 200 · ConfiguredBenefit[] |
| POST | `/administracion/beneficios` | Benefit | 201 · ConfiguredBenefit |
| PUT | `/administracion/beneficios/{identifier}` | Benefit | 200 · ConfiguredBenefit |
| GET | `/administracion/identidad` | — | 200 · — |
| PUT | `/administracion/identidad` | Identity | 200 · Identity |
| POST | `/administracion/productos` | ProductRegistration | 201 · RegisteredProduct |
| POST | `/administracion/productos/con-imagen` | Body_product_with_image_administracion_productos_con_imagen_post | 201 · ProductWithPhoto |
| PUT | `/administracion/productos/{identifier}/imagen` | Body_replace_photo_administracion_productos__identifier__imagen_put | 200 · Photo |
| DELETE | `/administracion/productos/{identifier}/imagenes/{image_id}` | — | 200 · — |
| GET | `/administracion/sucursales/{bid}/reparto` | — | 200 · Policy-Output |
| PUT | `/administracion/sucursales/{bid}/reparto` | Policy-Input | 200 · Policy-Output |
| POST | `/administradores` | AdminCreate | 201 · Activation |
| GET | `/administradores` | — | 200 · AccountList |
| GET | `/administradores/{id}` | — | 200 · Account |
| PATCH | `/administradores/{id}` | AdminPatch | 200 · Account |
| POST | `/administradores/{id}/codigo-activacion` | — | 200 · Activation |
| POST | `/administradores/{id}/reactivar` | — | 200 · Account |
| POST | `/administradores/{id}/restablecer-acceso` | — | 200 · Recovery |
| POST | `/administradores/{id}/revocar-sesiones` | — | 200 · Account |
| POST | `/administradores/{id}/suspender` | — | 200 · Account |
| POST | `/auth/activar-cuenta` | CodeRequest | 204 · — |
| POST | `/auth/cambiar-contrasena` | PasswordChange | 204 · — |
| POST | `/auth/login` | LoginRequest | 200 · TokenResponse |
| POST | `/auth/logout` | — | 204 · — |
| GET | `/auth/me` | — | 200 · SessionProfile |
| PATCH | `/auth/me` | ProfilePatch | 200 · SessionProfile |
| POST | `/auth/register` | CustomerRegistrationRequest | 201 · CustomerRegistrationResponse |
| POST | `/auth/restablecer-contrasena` | CodeRequest | 204 · — |
| GET | `/categorias` | — | 200 · CategoryListResponse |
| POST | `/categorias` | CategoryCreate | 201 · CategoryResponse |
| GET | `/categorias/{category_id}` | — | 200 · CategoryResponse |
| PATCH | `/categorias/{category_id}` | CategoryUpdate | 200 · CategoryResponse |
| DELETE | `/categorias/{category_id}` | — | 204 · — |
| PATCH | `/categorias/{category_id}/reactivar` | — | 200 · CategoryResponse |
| GET | `/clientes` | — | 200 · CustomerListResponse |
| POST | `/clientes` | CustomerCreate | 201 · CustomerResponse |
| GET | `/clientes/{customer_id}` | — | 200 · CustomerResponse |
| PATCH | `/clientes/{customer_id}` | CustomerUpdate | 200 · CustomerResponse |
| DELETE | `/clientes/{customer_id}` | — | 204 · — |
| PATCH | `/clientes/{customer_id}/reactivar` | — | 200 · CustomerResponse |
| POST | `/empleados` | EmployeeCreate | 201 · Activation |
| GET | `/empleados` | — | 200 · AccountList |
| GET | `/empleados/{id}` | — | 200 · Account |
| PATCH | `/empleados/{id}` | EmployeePatch | 200 · Account |
| POST | `/empleados/{id}/baja` | — | 200 · Account |
| POST | `/empleados/{id}/codigo-activacion` | — | 200 · Activation |
| POST | `/empleados/{id}/reactivar` | — | 200 · Account |
| POST | `/empleados/{id}/restablecer-acceso` | — | 200 · Recovery |
| POST | `/empleados/{id}/revocar-sesiones` | — | 200 · Account |
| POST | `/empleados/{id}/suspender` | — | 200 · Account |
| POST | `/facturas` | InvoiceCreate | 201 · InvoiceResponse |
| GET | `/facturas` | — | 200 · InvoiceResponse[] |
| GET | `/facturas/{invoice_id}` | — | 200 · InvoiceResponse |
| PATCH | `/facturas/{invoice_id}/estado` | InvoiceTransition | 200 · InvoiceResponse |
| GET | `/facturas/{invoice_id}/historial` | — | 200 · EventResponse[] |
| GET | `/health` | — | 200 · — |
| GET | `/health/database` | — | 200 · — |
| POST | `/inventario-operativo/{identifier}/movimiento` | — | 200 · MovementReceipt |
| GET | `/inventarios` | — | 200 · InventoryListResponse |
| POST | `/inventarios` | InventoryCreate | 201 · InventoryResponse |
| GET | `/inventarios/{inventory_id}` | — | 200 · InventoryResponse |
| PATCH | `/inventarios/{inventory_id}` | InventoryUpdate | 200 · InventoryResponse |
| POST | `/inventarios/{inventory_id}/ajustes` | InventoryAdjustmentCreate | 200 · InventoryResponse |
| POST | `/inventarios/{inventory_id}/entradas` | InventoryMovementCreate | 200 · InventoryResponse |
| GET | `/inventarios/{inventory_id}/movimientos` | — | 200 · InventoryMovementListResponse |
| POST | `/inventarios/{inventory_id}/salidas` | InventoryMovementCreate | 200 · InventoryResponse |
| POST | `/inventarios/{inventory_id}/traspasos` | InventoryTransferCreate | 200 · InventoryTransferResponse |
| POST | `/mi-perfil` | — | 200 · CustomerResponse |
| GET | `/mis-domicilios` | — | 200 · AddressRow[] |
| POST | `/mis-domicilios` | Address | 201 · AddressRow |
| PUT | `/mis-domicilios/{aid}` | Address | 200 · AddressRow |
| DELETE | `/mis-domicilios/{aid}` | — | 204 · — |
| POST | `/mis-pedidos` | CustomerOrderCreate | 201 · OrderResponse |
| GET | `/mis-pedidos` | — | 200 · OrderListResponse |
| GET | `/mis-pedidos/{order_id}` | — | 200 · OrderResponse |
| POST | `/mis-pedidos/{order_id}/cancelar` | — | 200 · OrderResponse |
| GET | `/mis-pedidos/{order_id}/historial` | — | 200 · CustomerOrderEvent[] |
| POST | `/movil/checkout` | Confirm | 201 · OrderId |
| POST | `/movil/cotizaciones` | QuoteRequest | 201 · Quotation |
| GET | `/movil/pedidos` | — | 200 · Tracking[] |
| GET | `/movil/pedidos/{oid}` | — | 200 · Tracking |
| GET | `/movil/sucursales/{bid}/catalogo` | — | 200 · ProductAvailable[] |
| POST | `/operacion/pedidos/{oid}/conciliar/{sid}` | Reconciliation | 200 · Settlement |
| POST | `/operacion/pedidos/{oid}/estado` | Transition | 200 · StateResult |
| PUT | `/operacion/pedidos/{oid}/repartidor` | Assignment-Input | 200 · Assigned |
| POST | `/pagos` | PaymentCreate | 201 · PaymentResponse |
| GET | `/pagos` | — | 200 · PaymentList |
| GET | `/pagos/metodos` | — | 200 · MethodResponse[] |
| GET | `/pagos/{payment_id}` | — | 200 · PaymentResponse |
| PATCH | `/pagos/{payment_id}/estado` | PaymentTransition | 200 · PaymentResponse |
| GET | `/pagos/{payment_id}/historial` | — | 200 · EventResponse[] |
| GET | `/pedidos` | — | 200 · OrderListResponse |
| POST | `/pedidos` | OrderCreate | 201 · OrderResponse |
| GET | `/pedidos/numero/{numero_pedido}` | — | 200 · OrderResponse |
| GET | `/pedidos/{order_id}` | — | 200 · OrderResponse |
| PATCH | `/pedidos/{order_id}/estado` | OrderStatusUpdate | 200 · OrderResponse |
| GET | `/pedidos/{order_id}/historial` | — | 200 · EventResponse[] |
| POST | `/pos/cajas` | RegisterCreate | 201 · RegisterOut |
| GET | `/pos/cajas` | — | 200 · RegisterOut[] |
| GET | `/pos/catalogo` | — | 200 · CatalogItem[] |
| GET | `/pos/categorias` | — | 200 · CategoryOut[] |
| POST | `/pos/checkout` | Checkout | 201 · TicketResponse |
| POST | `/pos/sesiones` | Open | 201 · ShiftOut |
| GET | `/pos/sesiones` | — | 200 · ShiftHistory[] |
| GET | `/pos/sesiones/activa` | — | 200 · — |
| GET | `/pos/sesiones/{sid}/arqueo` | — | 200 · TillBalance |
| POST | `/pos/sesiones/{sid}/carritos` | Basket | 201 · CartOut |
| GET | `/pos/sesiones/{sid}/carritos` | — | 200 · CartOut[] |
| DELETE | `/pos/sesiones/{sid}/carritos/{cid}` | — | 200 · Discarded |
| GET | `/pos/sesiones/{sid}/carritos/{cid}` | — | 200 · CartOut |
| POST | `/pos/sesiones/{sid}/cerrar` | Count | 200 · Closing |
| POST | `/pos/sesiones/{sid}/movimientos` | Movement | 200 · MovementOut |
| GET | `/pos/sesiones/{sid}/movimientos` | — | 200 · MovementOut[] |
| GET | `/pos/sesiones/{sid}/resumen` | — | 200 · SessionSales |
| PUT | `/pos/sucursales/{bid}/productos/{pid}` | — | 200 · Assignment-Output |
| DELETE | `/pos/sucursales/{bid}/productos/{pid}` | — | 200 · Assignment-Output |
| POST | `/pos/ventas/{vid}/devoluciones` | Refund | 201 · RefundOut |
| GET | `/pos/ventas/{vid}/devoluciones` | — | 200 · RefundOut[] |
| GET | `/productos` | — | 200 · ProductListResponse |
| POST | `/productos` | ProductCreate | 201 · ProductResponse |
| GET | `/productos/{product_id}` | — | 200 · ProductResponse |
| PATCH | `/productos/{product_id}` | ProductUpdate | 200 · ProductResponse |
| DELETE | `/productos/{product_id}` | — | 204 · — |
| PATCH | `/productos/{product_id}/reactivar` | — | 200 · ProductResponse |
| GET | `/reparto/asignadas` | — | 200 · Tracking[] |
| POST | `/reparto/asignadas/{oid}/estado` | Transition | 200 · StateResult |
| GET | `/reportes/canales` | — | 200 · object |
| GET | `/reportes/dashboard` | — | 200 · Dashboard |
| GET | `/reportes/inventarios` | — | 200 · InventoryResponse[] |
| GET | `/reportes/movimientos` | — | 200 · InventoryMovementResponse[] |
| GET | `/reportes/pagos` | — | 200 · PaymentAggregate[] |
| GET | `/reportes/productos` | — | 200 · ProductAggregate[] |
| GET | `/reportes/ventas` | — | 200 · SalesAggregate[] |
| GET | `/roles` | — | 200 · — |
| GET | `/sucursales` | — | 200 · BranchListResponse |
| POST | `/sucursales` | BranchCreate | 201 · BranchResponse |
| GET | `/sucursales-cercanas` | — | 200 · NearbyBranch[] |
| GET | `/sucursales/{branch_id}` | — | 200 · BranchResponse |
| PATCH | `/sucursales/{branch_id}` | BranchUpdate | 200 · BranchResponse |
| DELETE | `/sucursales/{branch_id}` | — | 204 · — |
| PATCH | `/sucursales/{branch_id}/reactivar` | — | 200 · BranchResponse |
| GET | `/tickets` | — | 200 · TicketResponse[] |
| POST | `/tickets/venta/{sale_id}` | — | 200 · TicketResponse |
| GET | `/tickets/{ticket_id}` | — | 200 · TicketResponse |
| GET | `/tickets/{ticket_id}/descargar` | — | 200 · string |
| GET | `/tickets/{ticket_id}/imprimir` | — | 200 · string |
| GET | `/usuarios` | — | 200 · PaginatedUsersResponse |
| POST | `/usuarios` | UserCreate | 201 · UserResponse |
| GET | `/usuarios/{user_id}` | — | 200 · UserResponse |
| PATCH | `/usuarios/{user_id}` | UserUpdate | 200 · UserResponse |
| DELETE | `/usuarios/{user_id}` | — | 200 · UserResponse |
| PATCH | `/usuarios/{user_id}/reactivar` | — | 200 · UserResponse |
| POST | `/ventas` | SaleCreate | 410 · — |
| GET | `/ventas` | — | 200 · SaleList |
| POST | `/ventas/expirar` | — | 200 · ExpirationResponse |
| GET | `/ventas/{sale_id}` | — | 200 · SaleResponse |
| POST | `/ventas/{sale_id}/cancelar` | CancelRequest | 200 · SaleResponse |
| GET | `/ventas/{sale_id}/historial` | — | 200 · EventResponse[] |
