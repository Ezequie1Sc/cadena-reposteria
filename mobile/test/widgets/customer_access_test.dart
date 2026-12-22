import 'package:dio/dio.dart';
import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/features/auth/data/repositories/auth_repository.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/screens/email_verification_screen.dart';
import 'package:dulcegestion_mobile/features/checkout/data/repositories/checkout_repository.dart';
import 'package:dulcegestion_mobile/shared/widgets/buttons/app_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Dio dio;
  late AuthRepository repo;
  final calls = <RequestOptions>[];
  final proof = 'a' * 64;
  setUp(() {
    calls.clear();
    dio = Dio();
    repo = AuthRepository(dio);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          calls.add(r);
          h.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: r,
              statusCode: 200,
              data: {
                'nonce': 'one-use',
                'web_client_id': '123-demo.apps.googleusercontent.com',
                'verificacion': proof,
                'cotizacion_id': 1,
                'sucursal_id': 7,
                'modalidad': 'DOMICILIO',
                'vence': '2030-01-01T00:00:00Z',
                'distancia_km': '2.45',
                'subtotal': '100',
                'descuento': '0',
                'envio': '20',
                'total': '120',
              },
            ),
          );
        },
      ),
    );
  });

  test('Reto de Google conserva nonce y audiencia pública', () async {
    expect(await repo.requestGoogleChallenge(), 'one-use');
    expect(repo.challengeAudience, '123-demo.apps.googleusercontent.com');
  });

  test('Cotización automática y sucursal explícita', () async {
    for (final id in [null, 7]) {
      final quote = await CheckoutRepository(dio).requestQuotation(
        modality: 'DOMICILIO',
        paymentMethod: 'CONTRA_ENTREGA',
        products: const [
          {'producto_id': 1, 'cantidad': 1},
        ],
        addressId: 4,
        branchId: id,
      );
      expect((calls.last.data as Map<String, dynamic>)['domicilio_id'], 4);
      expect((calls.last.data as Map<String, dynamic>)['sucursal_id'], id);
      expect(quote.distanceKm, 2.45);
      expect(quote.branchId, 7);
    }
  });

  for (final signup in [true, false]) {
    testWidgets(
      signup
          ? 'Verificar correo para el alta'
          : 'Recuperar contraseña con código',
      (tester) async {
        String? result;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [authRepositoryProvider.overrideWithValue(repo)],
            child: MaterialApp(
              theme: AppTheme.light,
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () async {
                      result = await Navigator.push<String>(
                        context,
                        MaterialPageRoute<String>(
                          builder: (_) => signup
                              ? const EmailVerificationScreen(
                                  email: 'Test@example.com',
                                )
                              : const ForgotPasswordScreen(),
                        ),
                      );
                    },
                    child: const Text('Abrir'),
                  ),
                ),
              ),
            ),
          ),
        );
        Future<void> tap(String text) async {
          final button = text == 'Verificar correo'
              ? find.byType(AppPrimaryButton)
              : find.text(text).last;
          await tester.ensureVisible(button);
          await tester.tap(button);
          await tester.pumpAndSettle();
        }

        await tap('Abrir');
        if (!signup) {
          await tester.enterText(
            find.byType(TextField).first,
            'Test@example.com',
          );
        }
        await tap(signup ? 'Reenviar código' : 'Enviar código');
        expect(
          (calls.first.data as Map<String, dynamic>)['proposito'],
          signup ? 'registro' : 'recuperacion',
        );
        expect(
          (calls.first.data as Map<String, dynamic>)['email'],
          'test@example.com',
        );
        for (var i = 0; i < 6; i++) {
          await tester.enterText(find.byType(TextField).at(i), '$i');
        }
        if (!signup) {
          for (final i in [6, 7]) {
            await tester.enterText(
              find.byType(TextField).at(i),
              'Dulces-del-sur-2026!',
            );
          }
        }
        await tester.pump();
        await tap(signup ? 'Verificar correo' : 'Guardar contraseña');
        expect((calls.last.data as Map<String, dynamic>)['codigo'], '012345');
        expect(calls.last.extra['skipAuth'], isTrue);
        expect(calls.last.followRedirects, isFalse);
        expect(find.text('Abrir'), findsOneWidget);
        if (signup) expect(result, proof);
        await tester.pump(const Duration(seconds: 6));
      },
      skip: !AppConfig.supportsCustomerEmailVerification,
    );
  }
}
