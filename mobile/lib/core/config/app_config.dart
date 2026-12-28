/// Configuración centralizada mediante --dart-define con aislamiento estricto
/// de ambientes (Production, Staging, Demo, Development).
///
/// - `production`: app normal comercial contra el backend Production.
/// - `staging`: app QA interna (`.staging`) contra Staging Sandbox.
/// - `demo`: app normal (`com.dulcegestion.mobile`) contra Staging Sandbox,
///   para la entrega de demostración. Nunca usa el backend Production.
enum AppEnvironment { development, staging, demo, production, invalid }

class EnvironmentValidationResult {
  const EnvironmentValidationResult({
    required this.isValid,
    required this.environment,
    this.errorMessage,
  });

  final bool isValid;
  final AppEnvironment environment;
  final String? errorMessage;
}

abstract final class AppConfig {
  static const String productionApiUrl =
      'https://cadena-reposteria.onrender.com';
  static const String stagingApiUrl =
      'https://dulcegestion-staging-v365.onrender.com';

  static const String productionAppId = 'com.dulcegestion.mobile';
  static const String stagingAppId = 'com.dulcegestion.mobile.staging';

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
  );

  static const String envName = String.fromEnvironment(
    'APP_ENV',
  );

  /// Web Client ID público de Google Cloud OAuth 2.0 (mismo `aud` que valida
  /// el backend FastAPI en `GOOGLE_CLIENT_IDS`). En demo también se admite la audiencia pública del desafío.
  static const String googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '',
  );

  static bool get hasGoogleClientId => googleWebClientId.trim().isNotEmpty;

  static AppEnvironment parseEnvironment(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'development':
      case 'dev':
        return AppEnvironment.development;
      case 'staging':
        return AppEnvironment.staging;
      case 'demo':
        return AppEnvironment.demo;
      case 'production':
        return AppEnvironment.production;
      default:
        return AppEnvironment.invalid;
    }
  }

  static AppEnvironment get environment => parseEnvironment(envName);

  static bool get isStaging => environment == AppEnvironment.staging;
  static bool get isProduction => environment == AppEnvironment.production;
  static bool get isDemo => environment == AppEnvironment.demo;

  /// Único criterio de ambiente Sandbox (backend Staging, Mercado Pago de
  /// prueba): QA (`staging`) y app normal de demostración (`demo`).
  /// Production y cualquier otro valor quedan excluidos.
  static bool isSandboxEnvironment(String env) =>
      env == 'staging' || env == 'demo';

  /// Ambientes que consumen el backend Staging con Mercado Pago Sandbox.
  static bool get usesSandboxBackend => isSandboxEnvironment(envName);

  /// Flujo de tarjeta Checkout API Native (solo Sandbox: QA y demo).
  static bool get supportsNativeCardFlow => usesSandboxBackend;

  /// Checkout Pro no se ofrece para compras nuevas en la app normal de
  /// demostración; queda en QA para diagnóstico y en el backend para
  /// conciliación histórica y la futura tienda web.
  static bool get offersCheckoutPro => !isDemo;

  /// URL de backend autorizada para cada ambiente.
  static String? authorizedApiUrlFor(String env) => switch (env) {
        'production' => productionApiUrl,
        'staging' || 'demo' => stagingApiUrl,
        _ => null,
      };

  /// Package Android autorizado para cada ambiente.
  static String? authorizedAppIdFor(String env) => switch (env) {
        'production' || 'demo' => productionAppId,
        'staging' => stagingAppId,
        _ => null,
      };

  /// Valida estrictamente la coherencia entre APP_ENV, API_BASE_URL y el
  /// flavor nativo Android (cuando está disponible).
  static EnvironmentValidationResult validateEnvironment({
    String? envOverride,
    String? urlOverride,
    String? nativeFlavor,
    String? nativeAppId,
  }) {
    final name = envOverride ?? envName;
    final env = parseEnvironment(name);
    final url = authorizedApiUrlFor(name);
    final appId = authorizedAppIdFor(name);
    final valid = url != null &&
        appId != null &&
        (urlOverride ?? apiBaseUrl) == url &&
        (nativeFlavor == null || nativeFlavor == name) &&
        (nativeAppId == null || nativeAppId == appId);
    return EnvironmentValidationResult(
      isValid: valid,
      environment: env,
      errorMessage: valid ? null : 'Configuración de ambiente inválida.',
    );
  }

  static bool matchesAndroid(
    Map<String, dynamic>? info, {
    String env = envName,
    String url = apiBaseUrl,
  }) =>
      info != null &&
      info['flavor'] == env &&
      info['flavorEnv'] == env &&
      info['packageName'] == info['applicationId'] &&
      info['applicationId'] is String &&
      info['authorizedApiUrl'] == url &&
      validateEnvironment(
        envOverride: env,
        urlOverride: url,
        nativeFlavor: info['flavor'] as String,
        nativeAppId: info['applicationId'] as String,
      ).isValid;

  /// URL de respaldo para emulador Android cuando se conecta al backend local.
  static const String androidEmulatorLocalUrl = 'http://10.0.2.2:8000';

  /// Timeouts pensados para absorber posibles arranques en frío de Render.
  static const Duration connectTimeout = Duration(seconds: 25);
  static const Duration receiveTimeout = Duration(seconds: 35);
  static const Duration sendTimeout = Duration(seconds: 25);

  /// Capacidades auditadas del backend FastAPI V3.6.2 para el rol CLIENTE.
  /// Google Sign-In: app normal (Production y demo). Deshabilitado en QA.
  static bool get supportsGoogleSignIn => isProduction || isDemo;
  static const bool supportsRefreshTokens = true;
  static const bool supportsSessionManagement = true;
  static bool get supportsCustomerEmailVerification => isStaging || isDemo;
  static bool get supportsCustomerPublicPasswordReset => isStaging || isDemo;
  static const bool supportsPublicGuestCatalog = false;
  static const bool supportsPromoCodes = false;

  /// Tarjetas guardadas fuera del alcance de V5.0: se ocultan sus accesos y
  /// la opción de guardar al pagar. La infraestructura (proveedor, pantallas,
  /// rutas, recuperación de altas) se conserva para una versión futura.
  /// Solo las pruebas de la infraestructura conservada lo activan.
  static bool get offersSavedCards => _offersSavedCards;
  static bool _offersSavedCards = false;
  // ignore: avoid_setters_without_getters
  static set debugOffersSavedCards(bool value) {
    assert(() {
      _offersSavedCards = value;
      return true;
    }());
  }

  static const bool supportsRemoteFavorites = false;
  static const bool supportsPushNotifications = false;
  static const bool supportsSelfAccountDeletion = false;
  static const bool supportsCfdiStamping = false;
}
