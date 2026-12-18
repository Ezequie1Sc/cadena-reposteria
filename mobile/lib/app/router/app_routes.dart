abstract final class AppRoutes {
  static const String splash = '/';
  static const String welcome = '/welcome';
  static const String login = '/login';
  static const String register = '/register';
  static const String verifyEmail = '/verify-email';
  static const String forgotPassword = '/forgot-password';

  // Destinos principales de pestañas
  static const String home = '/home';
  static const String catalog = '/catalog';
  static const String cart = '/cart';
  static const String orders = '/orders';
  static const String profile = '/profile';

  // Rutas secundarias
  static String productDetail(int id) => '/product/$id';
  static const String favorites = '/favorites';
  static const String branches = '/branches';
  static const String addresses = '/addresses';
  static const String addressForm = '/addresses/form';
  static const String purchase = '/payments/current';
  static const String paymentMethods = '/payments/methods';
  static const String addCard = '/payments/add-card';
  static const String checkout = '/checkout';
  static String orderConfirmation(int id) => '/order-confirmation/$id';
  static String speiPayment(int orderId) => '/payments/spei/$orderId';
  static String orderDetail(int id) => '/orders/$id';
  static String ticket(int id) => '/tickets/$id';
  static const String notifications = '/notifications';
  static const String editProfile = '/profile/edit';
  static const String savedCards = '/profile/cards';
  static const String security = '/profile/security';
  static const String settings = '/settings';
  static const String helpLegal = '/help-legal';
}
