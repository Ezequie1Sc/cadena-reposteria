// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations_gen.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appName => 'DulceGestión';

  @override
  String get brandTagline => 'REPOSTERÍA ARTESANAL';

  @override
  String get welcomeTitle => 'La felicidad tiene un sabor.';

  @override
  String get welcomeSubtitle =>
      'Descubre nuestros postres artesanales y disfruta tus favoritos sin salir de casa.';

  @override
  String get createAccount => 'Crear cuenta';

  @override
  String get signIn => 'Iniciar sesión';

  @override
  String get continueAsGuest => 'Continuar como invitado';

  @override
  String get welcomeBack => 'Bienvenido de nuevo';

  @override
  String get welcomeBackSubtitle => 'Tus momentos dulces te esperan';

  @override
  String get homeTab => 'Inicio';

  @override
  String get exploreTab => 'Explorar';

  @override
  String get cartTab => 'Carrito';

  @override
  String get ordersTab => 'Pedidos';

  @override
  String get profileTab => 'Perfil';

  @override
  String get addToCart => 'Agregar al carrito';

  @override
  String get continueCheckout => 'Continuar compra';

  @override
  String get confirmOrder => 'Confirmar pedido';

  @override
  String get noConnectionTitle => 'Sin conexión a internet';

  @override
  String get retry => 'Reintentar';

  @override
  String get cartTitle => 'Mi carrito';

  @override
  String get cartContinue => 'Continuar';

  @override
  String get estimatedSubtotal => 'Subtotal estimado';

  @override
  String get quoteDeliveryHint => 'Confirma el envío y el total al cotizar.';

  @override
  String get cartAdded => 'Agregado al carrito';

  @override
  String get viewCart => 'Ver carrito';

  @override
  String get undo => 'Deshacer';

  @override
  String get removedProduct => 'Producto eliminado';

  @override
  String get checkoutTitle => 'Finaliza tu compra';

  @override
  String get paymentMethods => 'Métodos de pago';

  @override
  String get viewDetails => 'Ver detalle';

  @override
  String get useLocation => 'Usar mi ubicación';

  @override
  String get saveAddress => 'Guardar dirección';

  @override
  String get closeNotice => 'Cerrar notificación';

  @override
  String checkoutProductCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count productos',
      one: '1 producto',
    );
    return '$_temp0';
  }
}
