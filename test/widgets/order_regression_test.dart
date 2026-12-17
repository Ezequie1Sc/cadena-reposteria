import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:dulcegestion_mobile/core/errors/app_exception.dart';
import 'package:dulcegestion_mobile/features/orders/data/repositories/orders_repository.dart';
import 'package:dulcegestion_mobile/shared/widgets/cards/app_cards.dart';
import 'package:dulcegestion_mobile/core/utils/money.dart';
import 'package:dulcegestion_mobile/app/theme/app_theme.dart';

void main() {
  testWidgets('Folio largo y total caben a 320 dp con texto al 200 %',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: ListView(
              children: [
                OrderCard(
                  folio: 'MOBILE-4526274-20261207-8535395',
                  status: 'EN_PREPARACION',
                  paymentStatus: 'PENDIENTE',
                  modality: 'DOMICILIO',
                  total: const Money.fromCentavos(12000000),
                  itemCount: 18,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
  test(
      'Una respuesta 200 sin cancelación del pedido solicitado conserva el estado previo',
      () async {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (r, h) => h.resolve(
            Response(
              requestOptions: r,
              statusCode: 200,
              data: {'id': 23, 'estado': 'PENDIENTE'},
            ),
          ),
        ),
      );
    await expectLater(
      OrdersRepository(dio).cancelOrder(23),
      throwsA(isA<AppException>()),
    );
  });
}
