import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_gen_en.dart';
import 'app_localizations_gen_es.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'localization/app_localizations_gen.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es')
  ];

  /// No description provided for @appName.
  ///
  /// In es, this message translates to:
  /// **'DulceGestión'**
  String get appName;

  /// No description provided for @brandTagline.
  ///
  /// In es, this message translates to:
  /// **'REPOSTERÍA ARTESANAL'**
  String get brandTagline;

  /// No description provided for @welcomeTitle.
  ///
  /// In es, this message translates to:
  /// **'La felicidad tiene un sabor.'**
  String get welcomeTitle;

  /// No description provided for @welcomeSubtitle.
  ///
  /// In es, this message translates to:
  /// **'Descubre nuestros postres artesanales y disfruta tus favoritos sin salir de casa.'**
  String get welcomeSubtitle;

  /// No description provided for @createAccount.
  ///
  /// In es, this message translates to:
  /// **'Crear cuenta'**
  String get createAccount;

  /// No description provided for @signIn.
  ///
  /// In es, this message translates to:
  /// **'Iniciar sesión'**
  String get signIn;

  /// No description provided for @continueAsGuest.
  ///
  /// In es, this message translates to:
  /// **'Continuar como invitado'**
  String get continueAsGuest;

  /// No description provided for @welcomeBack.
  ///
  /// In es, this message translates to:
  /// **'Bienvenido de nuevo'**
  String get welcomeBack;

  /// No description provided for @welcomeBackSubtitle.
  ///
  /// In es, this message translates to:
  /// **'Tus momentos dulces te esperan'**
  String get welcomeBackSubtitle;

  /// No description provided for @homeTab.
  ///
  /// In es, this message translates to:
  /// **'Inicio'**
  String get homeTab;

  /// No description provided for @exploreTab.
  ///
  /// In es, this message translates to:
  /// **'Explorar'**
  String get exploreTab;

  /// No description provided for @cartTab.
  ///
  /// In es, this message translates to:
  /// **'Carrito'**
  String get cartTab;

  /// No description provided for @ordersTab.
  ///
  /// In es, this message translates to:
  /// **'Pedidos'**
  String get ordersTab;

  /// No description provided for @profileTab.
  ///
  /// In es, this message translates to:
  /// **'Perfil'**
  String get profileTab;

  /// No description provided for @addToCart.
  ///
  /// In es, this message translates to:
  /// **'Agregar al carrito'**
  String get addToCart;

  /// No description provided for @continueCheckout.
  ///
  /// In es, this message translates to:
  /// **'Continuar compra'**
  String get continueCheckout;

  /// No description provided for @confirmOrder.
  ///
  /// In es, this message translates to:
  /// **'Confirmar pedido'**
  String get confirmOrder;

  /// No description provided for @noConnectionTitle.
  ///
  /// In es, this message translates to:
  /// **'Sin conexión a internet'**
  String get noConnectionTitle;

  /// No description provided for @retry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get retry;

  /// No description provided for @cartTitle.
  ///
  /// In es, this message translates to:
  /// **'Mi carrito'**
  String get cartTitle;

  /// No description provided for @cartContinue.
  ///
  /// In es, this message translates to:
  /// **'Continuar'**
  String get cartContinue;

  /// No description provided for @estimatedSubtotal.
  ///
  /// In es, this message translates to:
  /// **'Subtotal estimado'**
  String get estimatedSubtotal;

  /// No description provided for @quoteDeliveryHint.
  ///
  /// In es, this message translates to:
  /// **'Confirma el envío y el total al cotizar.'**
  String get quoteDeliveryHint;

  /// No description provided for @cartAdded.
  ///
  /// In es, this message translates to:
  /// **'Agregado al carrito'**
  String get cartAdded;

  /// No description provided for @viewCart.
  ///
  /// In es, this message translates to:
  /// **'Ver carrito'**
  String get viewCart;

  /// No description provided for @undo.
  ///
  /// In es, this message translates to:
  /// **'Deshacer'**
  String get undo;

  /// No description provided for @removedProduct.
  ///
  /// In es, this message translates to:
  /// **'Producto eliminado'**
  String get removedProduct;

  /// No description provided for @checkoutTitle.
  ///
  /// In es, this message translates to:
  /// **'Finaliza tu compra'**
  String get checkoutTitle;

  /// No description provided for @paymentMethods.
  ///
  /// In es, this message translates to:
  /// **'Métodos de pago'**
  String get paymentMethods;

  /// No description provided for @viewDetails.
  ///
  /// In es, this message translates to:
  /// **'Ver detalle'**
  String get viewDetails;

  /// No description provided for @useLocation.
  ///
  /// In es, this message translates to:
  /// **'Usar mi ubicación'**
  String get useLocation;

  /// No description provided for @saveAddress.
  ///
  /// In es, this message translates to:
  /// **'Guardar dirección'**
  String get saveAddress;

  /// No description provided for @closeNotice.
  ///
  /// In es, this message translates to:
  /// **'Cerrar notificación'**
  String get closeNotice;

  /// No description provided for @checkoutProductCount.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, one{1 producto} other{{count} productos}}'**
  String checkoutProductCount(int count);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
