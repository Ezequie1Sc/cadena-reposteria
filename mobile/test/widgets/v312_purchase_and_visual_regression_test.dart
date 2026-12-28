import 'dart:async';

import 'package:dulcegestion_mobile/app/router/app_router.dart';
import 'package:dulcegestion_mobile/app/router/app_routes.dart';
import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/core/errors/app_exception.dart';
import 'package:dulcegestion_mobile/core/storage/secure_storage_service.dart';
import 'package:dulcegestion_mobile/core/utils/money.dart';
import 'package:dulcegestion_mobile/features/auth/domain/entities/session_profile.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:dulcegestion_mobile/features/checkout/data/repositories/checkout_repository.dart';
import 'package:dulcegestion_mobile/features/checkout/presentation/providers/checkout_provider.dart';
import 'package:dulcegestion_mobile/features/orders/data/repositories/orders_repository.dart';
import 'package:dulcegestion_mobile/features/orders/domain/entities/order_tracking.dart';
import 'package:dulcegestion_mobile/features/orders/presentation/providers/orders_provider.dart';
import 'package:dulcegestion_mobile/features/payments/data/commercial_payment.dart';
import 'package:dulcegestion_mobile/features/payments/presentation/payment_visual.dart';
import 'package:dulcegestion_mobile/features/payments/presentation/screens/purchase_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class _MemStorage extends SecureStorageService {
  final Map<String, String> data = {};
  @override
  Future<String?> readReference(String key) async => data[key];
  @override
  Future<void> writeReference(String key, String? value) async {
    if (value == null) {
      data.remove(key);
    } else {
      data[key] = value;
    }
  }
}

class _FakeAuthNotifier extends AuthNotifier {
  _FakeAuthNotifier(this._initial);
  final AuthState _initial;

  @override
  AuthState build() => _initial;
}

class _MockCheckoutRepo extends Mock implements CheckoutRepository {}

class _MockOrdersRepo extends Mock implements OrdersRepository {}

const _testProfile = SessionProfile(
  id: 7,
  firstName: 'Cliente',
  lastName: 'Prueba',
  email: 'c@test.com',
  roleId: 3,
  role: 'CLIENTE',
  status: 'ACTIVO',
  active: true,
);

OrderTracking _tracking({
  int orderId = 42,
  String status = 'PENDIENTE',
  String paymentStatus = 'PENDIENTE',
}) {
  return OrderTracking(
    orderId: orderId,
    folio: 'PED-$orderId',
    branchId: 1,
    status: status,
    paymentStatus: paymentStatus,
    paymentMethod: 'MERCADO_PAGO',
    modality: 'RECOGIDA',
    subtotal: const Money.fromCentavos(10000),
    discount: const Money.fromCentavos(0),
    shipping: const Money.fromCentavos(0),
    total: const Money.fromCentavos(10000),
    items: const [],
    history: const [],
  );
}

void main() {
  group(
      'V3.1.2 PurchaseScreen — polling acotado, concurrencia, timeout y PopScope',
      () {
    testWidgets(
        'polling está limitado a 3 reintentos incluso tras múltiples eventos resumed',
        (tester) async {
      final storage = _MemStorage();
      final journal = PurchaseJournal(storage, 7);
      final refOp = PurchaseReference.begin(10, 'MERCADO_PAGO', '')
          .withIds(order: 42, payment: 99);
      await journal.save(refOp);

      final checkoutRepo = _MockCheckoutRepo();
      final ordersRepo = _MockOrdersRepo();
      var calls = 0;

      when(() => ordersRepo.getOrderTracking(42))
          .thenAnswer((_) async => _tracking(orderId: 42));
      when(() => checkoutRepo.checkoutPro(42, payment: 99))
          .thenAnswer((_) async {
        calls++;
        return HostedAttempt(
          99,
          'PENDIENTE',
          'PENDIENTE',
          DateTime.now().toUtc().add(const Duration(minutes: 10)),
          null,
          action: 'CONSULTAR',
          orderStatus: 'PENDIENTE',
          reservationStatus: 'ACTIVA',
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(
              () => _FakeAuthNotifier(
                const AuthState.authenticated(_testProfile),
              ),
            ),
            purchaseJournalProvider(7).overrideWithValue(journal),
            checkoutRepositoryProvider.overrideWithValue(checkoutRepo),
            ordersRepositoryProvider.overrideWithValue(ordersRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: PurchaseScreen(
              start: false,
              attemptId: refOp.attemptId,
              orderId: 42,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump();
      expect(calls, 1);

      for (var i = 0; i < 6; i++) {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
      }
      expect(calls, 4);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 10));
      expect(calls, 4);
    });

    testWidgets('timeout muestra mensaje de arranque en frío sin rechazo falso',
        (tester) async {
      final storage = _MemStorage();
      final journal = PurchaseJournal(storage, 7);
      final refOp = PurchaseReference.begin(11, 'MERCADO_PAGO', '')
          .withIds(order: 43, payment: 100);
      await journal.save(refOp);

      final checkoutRepo = _MockCheckoutRepo();
      final ordersRepo = _MockOrdersRepo();

      when(() => ordersRepo.getOrderTracking(43)).thenThrow(
        const AppException(
          type: AppErrorType.timeout,
          message: 'Tiempo de espera agotado',
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(
              () => _FakeAuthNotifier(
                const AuthState.authenticated(_testProfile),
              ),
            ),
            purchaseJournalProvider(7).overrideWithValue(journal),
            checkoutRepositoryProvider.overrideWithValue(checkoutRepo),
            ordersRepositoryProvider.overrideWithValue(ordersRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: PurchaseScreen(
              start: false,
              attemptId: refOp.attemptId,
              orderId: 43,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump();

      expect(find.textContaining('arranque en frío'), findsOneWidget);
      expect(find.textContaining('no fue rechazado'), findsOneWidget);
      expect(find.text('Pago rechazado'), findsNothing);
    });

    testWidgets('protege contra solicitudes simultáneas mientras busy es true',
        (tester) async {
      final storage = _MemStorage();
      final journal = PurchaseJournal(storage, 7);
      final refOp = PurchaseReference.begin(12, 'MERCADO_PAGO', '')
          .withIds(order: 44, payment: 101);
      await journal.save(refOp);

      final checkoutRepo = _MockCheckoutRepo();
      final ordersRepo = _MockOrdersRepo();
      final completer = Completer<OrderTracking>();
      var trackingCalls = 0;

      when(() => ordersRepo.getOrderTracking(44)).thenAnswer((_) {
        trackingCalls++;
        return completer.future;
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(
              () => _FakeAuthNotifier(
                const AuthState.authenticated(_testProfile),
              ),
            ),
            purchaseJournalProvider(7).overrideWithValue(journal),
            checkoutRepositoryProvider.overrideWithValue(checkoutRepo),
            ordersRepositoryProvider.overrideWithValue(ordersRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: PurchaseScreen(
              start: false,
              attemptId: refOp.attemptId,
              orderId: 44,
            ),
          ),
        ),
      );

      await tester.pump();
      expect(trackingCalls, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(trackingCalls, 1);

      completer.complete(_tracking(orderId: 44));
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
        'pago aprobado con pedido pendiente en backend no muestra éxito verde',
        (tester) async {
      final storage = _MemStorage();
      final journal = PurchaseJournal(storage, 7);
      final refOp = PurchaseReference.begin(13, 'MERCADO_PAGO', '')
          .withIds(order: 45, payment: 102);
      await journal.save(refOp);

      final checkoutRepo = _MockCheckoutRepo();
      final ordersRepo = _MockOrdersRepo();

      when(() => ordersRepo.getOrderTracking(45)).thenAnswer(
        (_) async => _tracking(orderId: 45, paymentStatus: 'PENDIENTE'),
      );
      when(() => checkoutRepo.checkoutPro(45, payment: 102)).thenAnswer(
        (_) async => HostedAttempt(
          102,
          'APROBADO',
          'APROBADO',
          DateTime.now().toUtc().add(const Duration(minutes: 10)),
          null,
          action: 'FINALIZAR',
          orderStatus: 'PENDIENTE',
          reservationStatus: 'ACTIVA',
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(
              () => _FakeAuthNotifier(
                const AuthState.authenticated(_testProfile),
              ),
            ),
            purchaseJournalProvider(7).overrideWithValue(journal),
            checkoutRepositoryProvider.overrideWithValue(checkoutRepo),
            ordersRepositoryProvider.overrideWithValue(ordersRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: PurchaseScreen(
              start: false,
              attemptId: refOp.attemptId,
              orderId: 45,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump();
      expect(find.text('¡Pedido confirmado!'), findsNothing);
      expect(find.textContaining('conciliando'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('V3.1.2 Experiencia visual — PaymentVisual, háptico único y accesibilidad',
      () {
    testWidgets(
        'háptico de éxito se activa una sola vez y sin mascota ni overflow en 320x568 con texto al 200% (claro y oscuro)',
        (tester) async {
      var hapticCount = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            hapticCount++;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final theme in [AppTheme.light, AppTheme.dark]) {
        for (final state in FinancialState.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 568),
                  textScaler: TextScaler.linear(2.0),
                ),
                child: PaymentVisual(
                  state: state,
                  title: 'Estado ${state.name}',
                  message: 'Descripción detallada del estado ${state.name}',
                  amountLabel: '\$548.00 MXN',
                  orderReference: 'PED-999',
                  actions: [
                    FilledButton(
                      onPressed: () {},
                      child: const Text('Acción principal'),
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 250));
          expect(find.byType(Image), findsNothing);
          expect(tester.takeException(), isNull);
        }
      }
      expect(hapticCount, 2);
    });

    testWidgets(
        'routerProvider no redirige automáticamente a /payments/current cuando existe un intento histórico',
        (tester) async {
      final storage = _MemStorage();
      final journal = PurchaseJournal(storage, 7);
      await journal.save(
        PurchaseReference.begin(55, 'MERCADO_PAGO', '').withIds(order: 88),
      );

      late GoRouter router;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(
              () => _FakeAuthNotifier(
                const AuthState.authenticated(_testProfile),
              ),
            ),
            purchaseJournalProvider(7).overrideWithValue(journal),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              router = ref.watch(routerProvider);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(
        router.routeInformationProvider.value.uri.path,
        isNot(AppRoutes.purchase),
      );
    });
  });
}
