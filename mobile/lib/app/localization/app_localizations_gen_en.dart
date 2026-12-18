// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations_gen.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'DulceGestión';

  @override
  String get brandTagline => 'ARTISANAL PATISSERIE';

  @override
  String get welcomeTitle => 'Happiness has a flavor.';

  @override
  String get welcomeSubtitle =>
      'Discover our artisanal pastries and enjoy your favorites from home.';

  @override
  String get createAccount => 'Create account';

  @override
  String get signIn => 'Sign in';

  @override
  String get continueAsGuest => 'Continue as guest';

  @override
  String get welcomeBack => 'Welcome back';

  @override
  String get welcomeBackSubtitle => 'Your sweet moments await';

  @override
  String get homeTab => 'Home';

  @override
  String get exploreTab => 'Explore';

  @override
  String get cartTab => 'Cart';

  @override
  String get ordersTab => 'Orders';

  @override
  String get profileTab => 'Profile';

  @override
  String get addToCart => 'Add to cart';

  @override
  String get continueCheckout => 'Continue to checkout';

  @override
  String get confirmOrder => 'Confirm order';

  @override
  String get noConnectionTitle => 'No internet connection';

  @override
  String get retry => 'Retry';

  @override
  String get cartTitle => 'My cart';

  @override
  String get cartContinue => 'Continue';

  @override
  String get estimatedSubtotal => 'Estimated subtotal';

  @override
  String get quoteDeliveryHint =>
      'Get a quote to confirm delivery and the total.';

  @override
  String get cartAdded => 'Added to cart';

  @override
  String get viewCart => 'View cart';

  @override
  String get undo => 'Undo';

  @override
  String get removedProduct => 'Product removed';

  @override
  String get checkoutTitle => 'Checkout';

  @override
  String get paymentMethods => 'Payment methods';

  @override
  String get viewDetails => 'View details';

  @override
  String get useLocation => 'Use my location';

  @override
  String get saveAddress => 'Save address';

  @override
  String get closeNotice => 'Dismiss notification';

  @override
  String checkoutProductCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }
}
