import 'package:dio/dio.dart';
import '../config/app_config.dart';

class OriginGuard extends Interceptor {
  const OriginGuard({
    this.base = AppConfig.apiBaseUrl,
    this.env = AppConfig.envName,
  });
  final String base;
  final String env;
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final uri = options.uri;
    if (!{AppConfig.productionApiUrl, AppConfig.stagingApiUrl}.contains(base) ||
        (env.isNotEmpty && AppConfig.authorizedApiUrlFor(env) != base) ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.origin != base ||
        // En Staging, Google solo desde la app normal demo (nunca QA).
        (base == AppConfig.stagingApiUrl &&
            env != 'demo' &&
            uri.path.startsWith('/auth/google')) ||
        uri.hasFragment) {
      handler.reject(DioException(requestOptions: options));
      return;
    }
    options.followRedirects = false;
    options.maxRedirects = 0;
    handler.next(options);
  }
}
