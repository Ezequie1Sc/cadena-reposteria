import 'package:dio/dio.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/error_interceptor.dart';
import '../../domain/entities/customer_address.dart';

class AddressesRepository {
  AddressesRepository(this._dio);
  final Dio _dio;

  Future<List<CustomerAddress>> getAddresses() async {
    try {
      final response = await _dio.get<List<dynamic>>(ApiEndpoints.addresses);
      return (response.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CustomerAddress.fromJson)
          .toList();
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<CustomerAddress> createAddress(CustomerAddress address) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.addresses,
        data: address.toPayload(),
      );
      return CustomerAddress.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<CustomerAddress> updateAddress(int id, CustomerAddress address) async {
    try {
      final response = await _dio.put<Map<String, dynamic>>(
        ApiEndpoints.addressById(id),
        data: address.toPayload(),
      );
      return CustomerAddress.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<void> deleteAddress(int id) async {
    try {
      await _dio.delete<void>(ApiEndpoints.addressById(id));
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }
}
