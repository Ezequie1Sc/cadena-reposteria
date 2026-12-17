import 'package:dio/dio.dart';
import '../config/app_config.dart';

class OriginGuard extends Interceptor {
  const OriginGuard({this.base = AppConfig.apiBaseUrl});
  final String base;
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final uri = options.uri;
    if (!{AppConfig.productionApiUrl, AppConfig.stagingApiUrl}.contains(base) ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.origin != base ||
        (base == AppConfig.stagingApiUrl &&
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
