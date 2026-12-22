/// Endpoints reales auditados contra el contrato OpenAPI de FastAPI V3.5.0.
abstract final class ApiEndpoints {
  // Salud
  static const String health = '/health';

  // Autenticación, Google Sign-In, sesiones persistentes y perfil
  static const String login = '/auth/login';
  static const String register = '/auth/register';
  static const String logout = '/auth/logout';
  static const String refresh = '/auth/refresh';
  static const String googleChallenge = '/auth/google/challenge';
  static const String googleAuth = '/auth/google';
  static const String googleLink = '/auth/google/link';
  static const String sessions = '/auth/sessions';
  static String sessionById(String sessionId) => '/auth/sessions/$sessionId';
  static const String me = '/auth/me';
  static const String changePassword = '/auth/cambiar-contrasena';
  static const String activateAccount = '/auth/activar-cuenta';
  static const String resetPassword = '/auth/restablecer-contrasena';
  static const requestCustomerCode = '/auth/clientes/solicitar-codigo';
  static const verifyCustomerEmail = '/auth/clientes/verificar-correo';
  static const resetCustomerPassword = '/auth/clientes/restablecer-contrasena';
  static const String ensureCustomerProfile = '/mi-perfil';

  // Sucursales
  static const String branches = '/sucursales';
  static String branchDetail(int branchId) => '/sucursales/$branchId';
  static const String nearbyBranches = '/sucursales-cercanas';

  // Catálogo y productos
  static const String categories = '/categorias';
  static const String products = '/productos';
  static String productDetail(int productId) => '/productos/$productId';
  static String mobileBranchCatalog(int branchId) =>
      '/movil/sucursales/$branchId/catalogo';

  // Domicilios del cliente
  static const String addresses = '/mis-domicilios';
  static String addressById(int addressId) => '/mis-domicilios/$addressId';

  // Comercio móvil (cotización, checkout, Checkout Pro y seguimiento)
  static const String mobileQuotes = '/movil/cotizaciones';
  static const String mobileCheckout = '/movil/checkout';
  static const String mobileOrders = '/movil/pedidos';
  static String mobileOrderTracking(int orderId) => '/movil/pedidos/$orderId';
  static String mobileCheckoutPro(int orderId) =>
      '/movil/pedidos/$orderId/checkout-pro';

  // Pagos nativos y cartera digital (FastAPI V3.6.3)
  static const String mobilePaymentCapabilities = '/movil/pagos/capacidades';
  static const String mobilePaymentContext = '/movil/pagos/contexto';
  static String mobileNativePayments(int orderId) =>
      '/movil/pedidos/$orderId/pagos-nativos';
  static String mobileNativePaymentDetail(int orderId, int paymentId) =>
      '/movil/pedidos/$orderId/pagos-nativos/$paymentId';
  static String mobileNativePaymentRecovery(int orderId) =>
      '/movil/pedidos/$orderId/pagos-nativos/recuperacion';
  static String mobileNativePaymentResolution(int orderId) =>
      '/movil/pedidos/$orderId/pagos-nativos/resolucion';
  static String mobileNativePaymentThreeDs(int orderId, int paymentId) =>
      '/movil/pedidos/$orderId/pagos-nativos/$paymentId/3ds';
  static const String mobileWalletCards = '/movil/cartera/tarjetas';
  static const String mobileWalletCardRecovery =
      '/movil/cartera/tarjetas/recuperacion';
  static const String mobileWalletCardResolution =
      '/movil/cartera/tarjetas/resolucion';
  static String mobileWalletCardDefault(String cardId) =>
      '/movil/cartera/tarjetas/$cardId/predeterminada';
  static String mobileWalletCardById(String cardId) =>
      '/movil/cartera/tarjetas/$cardId';

  // Pedidos históricos y cancelación
  static const String myOrders = '/mis-pedidos';
  static String myOrderDetail(int orderId) => '/mis-pedidos/$orderId';
  static String cancelMyOrder(int orderId) => '/mis-pedidos/$orderId/cancelar';
  static String myOrderHistory(int orderId) =>
      '/mis-pedidos/$orderId/historial';

  // Pagos manuales (SPEI) — No usar como catálogo de Mercado Pago
  static const String paymentMethods = '/pagos/metodos';
  static const String payments = '/pagos';
  static String paymentDetail(int paymentId) => '/pagos/$paymentId';

  // Tickets y solicitudes de factura
  static const String tickets = '/tickets';
  static String ticketDetail(int ticketId) => '/tickets/$ticketId';
  static String ticketDownload(int ticketId) => '/tickets/$ticketId/descargar';
  static const String invoices = '/facturas';
  static String invoiceDetail(int invoiceId) => '/facturas/$invoiceId';
}
