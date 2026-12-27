/// Catálogo centralizado de recursos oficiales de DulceGestión Mobile V3.0.1 Editorial.
/// Prioriza SVG para recursos vectoriales y WebP para fotografías e ilustraciones.
abstract final class AppAssets {
  // 01. Branding
  static const String logoFull = 'assets/branding/logo_full.svg';
  static const String logoWordmark = 'assets/branding/logo_wordmark.svg';
  static const String logoInverse = 'assets/branding/logo_inverse.svg';
  static const String userPlaceholder = 'assets/branding/user_placeholder.svg';
  static const String bakeryBag = 'assets/branding/bakery_bag.webp';
  static const String bakeryBox = 'assets/branding/bakery_box.webp';
  static const String appIcon = 'assets/branding/app_icon.png';
  static const String appIconForeground =
      'assets/branding/app_icon_foreground.png';

  // 02. Mascota oficial (uso estratégico según reglas de marca)
  static const String chefWelcome = 'assets/mascot/chef_welcome.webp';
  static const String chefAuth = 'assets/mascot/chef_auth.webp';
  static const String mascotAvatar = 'assets/mascot/mascot_avatar.webp';
  static const String mascotDefault = 'assets/mascot/mascot_default.webp';
  static const String chefPreparingOrder =
      'assets/mascot/chef_preparing_order.webp';
  static const String chefOrderReady = 'assets/mascot/chef_order_ready.webp';
  static const String chefEmailVerification =
      'assets/mascot/chef_email_verification.webp';
  static const String chefPasswordRecovery =
      'assets/mascot/chef_password_recovery.webp';

  // 03. Fondos
  static const String backgroundAuth = 'assets/backgrounds/background_auth.svg';
  static const String backgroundWelcome =
      'assets/backgrounds/background_welcome.svg';

  // 04. Iconos de acciones
  static const String actionAdd = 'assets/icons/actions/action_add.svg';
  static const String actionFilter = 'assets/icons/actions/action_filter.svg';
  static const String actionRemove = 'assets/icons/actions/action_remove.svg';
  static const String actionShare = 'assets/icons/actions/action_share.svg';

  // 04. Iconos de categorías
  static const String categoryAll = 'assets/icons/categories/category_all.svg';
  static const String categoryBakery =
      'assets/icons/categories/category_bakery.svg';
  static const String categoryCakes =
      'assets/icons/categories/category_cakes.svg';
  static const String categoryChocolates =
      'assets/icons/categories/category_chocolates.svg';
  static const String categoryCookies =
      'assets/icons/categories/category_cookies.svg';
  static const String categoryCroissants =
      'assets/icons/categories/category_croissants.svg';
  static const String categoryCupcakes =
      'assets/icons/categories/category_cupcakes.svg';
  static const String categoryDefault =
      'assets/icons/categories/category_default.svg';
  static const String categoryDesserts =
      'assets/icons/categories/category_desserts.svg';
  static const String categoryDonuts =
      'assets/icons/categories/category_donuts.svg';
  static const String categoryDrinks =
      'assets/icons/categories/category_drinks.svg';
  static const String categoryFlan = 'assets/icons/categories/category_flan.svg';

  // 04. Iconos de navegación
  static const String navHome = 'assets/icons/navigation/nav_home.svg';
  static const String navSearch = 'assets/icons/navigation/nav_search.svg';
  static const String navCart = 'assets/icons/navigation/nav_cart.svg';
  static const String navOrders = 'assets/icons/navigation/nav_orders.svg';
  static const String navProfile = 'assets/icons/navigation/nav_profile.svg';
  static const String navFavorites =
      'assets/icons/navigation/nav_favorites.svg';

  // 05. Estados vacíos y placeholders
  static const String chefEmptyCart = 'assets/empty_states/chef_empty_cart.webp';
  static const String chefEmptyFavorites =
      'assets/empty_states/chef_empty_favorites.webp';
  static const String chefEmptyOrders =
      'assets/empty_states/chef_empty_orders.webp';
  static const String chefSearch = 'assets/empty_states/chef_search.webp';
  static const String productPlaceholder =
      'assets/empty_states/product_placeholder.svg';
  static const String storePlaceholder =
      'assets/empty_states/store_placeholder.webp';

  // 06. Feedback y pagos
  static const String chefConnectionError =
      'assets/feedback/chef_connection_error.webp';
  static const String chefOrderSuccess =
      'assets/feedback/chef_order_success.webp';
  static const String chefPaymentFailed =
      'assets/feedback/chef_payment_failed.webp';
  static const String chefPaymentPending =
      'assets/feedback/chef_payment_pending.webp';

  // 07. Banners fotográficos demostrativos del carrusel del Home (16:9).
  static const String bannerNewCake = 'assets/banners/banner_new_cake.webp';
  static const String bannerCupcakesPromo =
      'assets/banners/banner_cupcakes_promo.webp';
  static const String bannerFreshBakery =
      'assets/banners/banner_fresh_bakery.webp';
  static const String bannerCoffeeCookies =
      'assets/banners/banner_coffee_cookies.webp';

  /// Los textos solo se usan como descripción accesible: los banners ya
  /// incluyen su composición y no llevan capas superpuestas.
  static const List<HomeBannerAsset> homeBanners = [
    HomeBannerAsset(
      assetPath: bannerNewCake,
      eyebrow: 'Novedad',
      title: 'Nuevo pastel de fresas',
    ),
    HomeBannerAsset(
      assetPath: bannerCupcakesPromo,
      eyebrow: 'Cupcakes',
      title: 'Cupcakes artesanales',
    ),
    HomeBannerAsset(
      assetPath: bannerFreshBakery,
      eyebrow: 'Panadería',
      title: 'Pan recién horneado',
    ),
    HomeBannerAsset(
      assetPath: bannerCoffeeCookies,
      eyebrow: 'Café y galletas',
      title: 'Café con galletas',
    ),
  ];

  // 08. Patrones
  static const String patternBurgundy = 'assets/patterns/pattern_burgundy.svg';
  static const String patternCream = 'assets/patterns/pattern_cream.svg';

  // 09. Elementos decorativos
  static const String decorativeSparkles =
      'assets/decorative/decorative_sparkles.svg';
  static const String organicShapes = 'assets/decorative/organic_shapes.svg';
  static const String wavesBottom = 'assets/decorative/waves_bottom.svg';
  static const String wavesTop = 'assets/decorative/waves_top.svg';

  /// Resuelve el icono SVG oficial correspondiente al nombre de una categoría
  /// recibida dinámicamente del backend.
  /// - Normaliza mayúsculas, acentos y espacios redundantes.
  /// - Prioriza términos específicos (ej. cupcakes, chocolate caliente) sobre generales.
  /// - Usa coincidencias por palabras completas o prefijos de palabra para evitar
  ///   falsos positivos como «te» dentro de «temporada» o «gluten».
  /// - Devuelve [categoryDefault] para categorías nuevas o no reconocidas.
  /// Fotografía WebP (fondo transparente) de la categoría, con la misma
  /// clasificación que [categoryIconForName]. Fallback: `category_default`.
  static String categoryPhotoForName(String rawName) {
    final icon = categoryIconForName(rawName);
    final file = icon.split('/').last.replaceAll('.svg', '.webp');
    return '$categoryPhotoDir$file';
  }

  static const String categoryPhotoDir = 'assets/category/';
  static const String categoryPhotoAll = '${categoryPhotoDir}category_all.webp';
  static const String categoryPhotoDefault =
      '${categoryPhotoDir}category_default.webp';

  static String categoryIconForName(String rawName) {
    final normalized = _normalize(rawName);
    if (normalized.isEmpty ||
        normalized == 'todos' ||
        normalized == 'todas' ||
        normalized == 'all') {
      return categoryAll;
    }

    final tokens = normalized.split(' ').where((t) => t.isNotEmpty).toList();

    // 1. Bebidas compuestas específicas antes de «chocolate»
    if (_hasPhrase(normalized, ['chocolate caliente', 'te helado', 'te chai', 'te verde', 'te negro', 'cafe frio'])) {
      return categoryDrinks;
    }

    // 2. Cupcakes y panquecitos ANTES de cakes/pasteles
    if (_matchesWordOrPrefix(tokens, ['cupcake', 'muffin', 'magdalena', 'mantecada', 'panque', 'ponque'])) {
      return categoryCupcakes;
    }

    // 3. Croissants y hojaldre
    if (_matchesWordOrPrefix(tokens, ['croissant', 'hojaldre', 'cuernito', 'strudel'])) {
      return categoryCroissants;
    }

    // 4. Donas
    if (_matchesWordOrPrefix(tokens, ['dona', 'donut', 'rosquilla', 'berlinesa'])) {
      return categoryDonuts;
    }

    // 5. Galletas
    if (_matchesWordOrPrefix(tokens, ['galleta', 'cookie', 'polvoron', 'macaron', 'biscotti'])) {
      return categoryCookies;
    }

    // 6. Flanes y natillas
    if (_matchesWordOrPrefix(tokens, ['flan', 'gelatina', 'natilla', 'pudin', 'pudding'])) {
      return categoryFlan;
    }

    // 7. Chocolates
    if (_matchesWordOrPrefix(tokens, ['chocolate', 'cacao', 'trufa', 'brownie', 'bombon'])) {
      return categoryChocolates;
    }

    // 8. Pasteles y tartas
    if (_matchesWordOrPrefix(tokens, ['pastel', 'torta', 'cake', 'tarta', 'cheesecake', 'pay'])) {
      return categoryCakes;
    }

    // 9. Panadería (antes de «dulce» para que «Pan dulce» resuelva a panadería)
    if (_matchesExactWord(tokens, ['pan', 'panes']) ||
        _matchesWordOrPrefix(tokens, ['panaderia', 'bolleria', 'bakery', 'concha', 'brioche', 'baguette', 'hogaza'])) {
      return categoryBakery;
    }

    // 10. Bebidas (coincidencia de palabra completa para «te» / «tes» / «chai»)
    if (_matchesExactWord(tokens, ['te', 'tes', 'tea', 'chai']) ||
        _matchesWordOrPrefix(tokens, [
          'bebida',
          'cafe',
          'cafeteria',
          'frappe',
          'malteada',
          'drink',
          'smoothie',
          'licuado',
          'latte',
          'capuchino',
          'matcha',
          'tisana',
          'infusion',
          'jugo',
          'refresco',
        ])) {
      return categoryDrinks;
    }

    // 11. Postres individuales
    if (_matchesWordOrPrefix(tokens, ['postre', 'reposteria', 'dulce', 'dessert', 'mousse', 'tiramisu'])) {
      return categoryDesserts;
    }

    return categoryDefault;
  }

  static String _normalize(String value) {
    final lower = value
        .trim()
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('à', 'a')
        .replaceAll('ä', 'a')
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll('ë', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ì', 'i')
        .replaceAll('ï', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ò', 'o')
        .replaceAll('ö', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ù', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ñ', 'n');
    return lower.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  }

  static bool _hasPhrase(String normalized, List<String> phrases) {
    for (final phrase in phrases) {
      if (normalized == phrase ||
          normalized.startsWith('$phrase ') ||
          normalized.endsWith(' $phrase') ||
          normalized.contains(' $phrase ')) {
        return true;
      }
    }
    return false;
  }

  static bool _matchesExactWord(List<String> tokens, List<String> words) {
    for (final token in tokens) {
      if (words.contains(token)) return true;
    }
    return false;
  }

  static bool _matchesWordOrPrefix(List<String> tokens, List<String> stems) {
    for (final token in tokens) {
      for (final stem in stems) {
        if (token == stem || token.startsWith(stem)) {
          return true;
        }
      }
    }
    return false;
  }
}

class HomeBannerAsset {
  const HomeBannerAsset({
    required this.assetPath,
    required this.eyebrow,
    required this.title,
  });

  final String assetPath;
  final String eyebrow;
  final String title;
}
