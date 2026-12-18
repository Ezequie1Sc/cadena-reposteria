import 'package:flutter/widgets.dart';

/// Localización centralizada (es-MX por defecto, preparada para en).
class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        const AppLocalizations(Locale('es', 'MX'));
  }

  bool get isEnglish => locale.languageCode == 'en';

  String get appName => 'DulceGestión';
  String get brandTagline =>
      isEnglish ? 'ARTISANAL PATISSERIE' : 'REPOSTERÍA ARTESANAL';
  String get welcomeTitle =>
      isEnglish ? 'Happiness has a flavor.' : 'La felicidad tiene un sabor.';
  String get welcomeSubtitle => isEnglish
      ? 'Discover our artisanal pastries and enjoy your favorites from home.'
      : 'Descubre nuestros postres artesanales y disfruta tus favoritos sin salir de casa.';
  String get createAccount => isEnglish ? 'Create account' : 'Crear cuenta';
  String get signIn => isEnglish ? 'Sign in' : 'Iniciar sesión';
  String get continueAsGuest =>
      isEnglish ? 'Continue as guest' : 'Continuar como invitado';
  String get homeTab => isEnglish ? 'Home' : 'Inicio';
  String get exploreTab => isEnglish ? 'Explore' : 'Explorar';
  String get cartTab => isEnglish ? 'Cart' : 'Carrito';
  String get ordersTab => isEnglish ? 'Orders' : 'Pedidos';
  String get profileTab => isEnglish ? 'Profile' : 'Perfil';
  String get addToCart => isEnglish ? 'Add to cart' : 'Agregar al carrito';
  String get continueCheckout =>
      isEnglish ? 'Continue to checkout' : 'Continuar compra';
  String get confirmOrder => isEnglish ? 'Confirm order' : 'Confirmar pedido';
  String get retry => isEnglish ? 'Retry' : 'Reintentar';

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => ['es', 'en'].contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async =>
      AppLocalizations(locale);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
