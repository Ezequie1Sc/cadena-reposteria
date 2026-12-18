import 'package:dio/dio.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/error_interceptor.dart';
import '../../domain/entities/branch.dart';

class BranchesRepository {
  BranchesRepository(this._dio);
  final Dio _dio;

  Future<List<Branch>> getBranches({String? query}) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.branches,
        queryParameters: {
          'solo_activos': true,
          if (query != null && query.trim().isNotEmpty)
            'busqueda': query.trim(),
        },
      );
      final list = (response.data?['sucursales'] as List<dynamic>? ?? const []);
      return list
          .whereType<Map<String, dynamic>>()
          .map(Branch.fromJson)
          .toList();
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<Branch> getBranchById(int branchId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.branchDetail(branchId),
      );
      return Branch.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<List<NearbyBranch>> getNearbyBranches({
    required double latitude,
    required double longitude,
    int limit = 5,
  }) async {
    try {
      final response = await _dio.get<List<dynamic>>(
        ApiEndpoints.nearbyBranches,
        queryParameters: {
          'latitud': latitude,
          'longitud': longitude,
          'limit': limit,
        },
      );
      return (response.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(NearbyBranch.fromJson)
          .toList();
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }
}
