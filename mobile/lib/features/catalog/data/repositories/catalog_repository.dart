import 'package:dio/dio.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/error_interceptor.dart';
import '../../domain/entities/catalog_models.dart';

class CatalogRepository {
  CatalogRepository(this._dio);
  final Dio _dio;

  Future<List<CategoryItem>> getCategories() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.categories,
        queryParameters: const {'solo_activos': true},
      );
      final list = response.data?['categorias'] as List<dynamic>? ?? const [];
      return list
          .whereType<Map<String, dynamic>>()
          .map(CategoryItem.fromJson)
          .toList();
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<List<BranchProduct>> getBranchCatalog({
    required int branchId,
    int limit = 50,
    int offset = 0,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get<List<dynamic>>(
        ApiEndpoints.mobileBranchCatalog(branchId),
        queryParameters: {'limit': limit, 'offset': offset},
        cancelToken: cancelToken,
      );
      return (response.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(BranchProduct.fromMobileCatalogJson)
          .toList();
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<List<BranchProduct>> searchGlobalProducts({
    String? query,
    int? categoryId,
    int limit = 50,
    int offset = 0,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.products,
        queryParameters: {
          'solo_activos': true,
          'limit': limit,
          'offset': offset,
          if (query != null && query.trim().isNotEmpty)
            'busqueda': query.trim(),
          if (categoryId != null) 'categoria_id': categoryId,
        },
        cancelToken: cancelToken,
      );
      final list = response.data?['productos'] as List<dynamic>? ?? const [];
      return list
          .whereType<Map<String, dynamic>>()
          .map(BranchProduct.fromProductDetailJson)
          .toList();
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<BranchProduct> getProductDetail(
    int productId, {
    int knownStock = 0,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.productDetail(productId),
      );
      return BranchProduct.fromProductDetailJson(
        response.data ?? const {},
        stock: knownStock,
      );
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }
}
