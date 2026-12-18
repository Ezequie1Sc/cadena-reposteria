import 'package:dio/dio.dart';
import 'package:dulcegestion_mobile/core/errors/app_exception.dart';
import 'package:dulcegestion_mobile/features/checkout/data/repositories/checkout_repository.dart';
import 'package:dulcegestion_mobile/features/payments/data/commercial_payment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Checkout Pro envía la misma clave al crear y sólo pago_id al verificar',
      () async {
    final requests = <RequestOptions>[];
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (req, handler) {
            requests.add(req);
            handler.resolve(
              Response(
                requestOptions: req,
                statusCode: 200,
                data: {
                  'pago_id': 12,
                  'estado': 'PENDIENTE',
                  'estado_checkout': 'CREANDO',
                  'checkout_url': null,
                  'vence': '2035-04-08T09:00:00Z',
                },
              ),
            );
          },
        ),
      );
    addTearDown(dio.close);
    final repo = CheckoutRepository(dio);
    await repo.checkoutPro(15, creationKey: 'reintento-fixture');
    await repo.checkoutPro(15, creationKey: 'reintento-fixture');
    final pending = await repo.checkoutPro(15, payment: 12);
    expect(
      requests.map((r) => r.path).toSet(),
      {'/movil/pedidos/15/checkout-pro'},
    );
    expect(requests.map((r) => r.method), ['POST', 'POST', 'GET']);
    expect(
      requests
          .take(2)
          .every((r) => r.headers['Idempotency-Key'] == 'reintento-fixture'),
      isTrue,
    );
    expect(requests.last.queryParameters, {'pago_id': 12});
    expect(requests.last.headers.containsKey('Idempotency-Key'), isFalse);
    expect(pending.canOpen, isFalse);
  });
  for (final code in [401, 403, 404, 409, 429, 503]) {
    test('Checkout Pro conserva HTTP $code como error verificable', () async {
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (req, handler) => handler.reject(
              DioException(
                requestOptions: req,
                type: DioExceptionType.badResponse,
                response: Response(requestOptions: req, statusCode: code),
              ),
            ),
          ),
        );
      addTearDown(dio.close);
      await expectLater(
        CheckoutRepository(dio).checkoutPro(15),
        throwsA(
          isA<AppException>().having((e) => e.statusCode, 'status', code),
        ),
      );
    });
  }
  test('Una discrepancia financiera impide presentar éxito', () {
    final result =
        HostedAttempt(7, 'APROBADO', 'EN_DISPUTA', DateTime.utc(2032), null);
    expect(result.state, isNot(FinancialState.approved));
  });
}
