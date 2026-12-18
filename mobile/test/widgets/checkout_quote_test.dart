import 'dart:async';

import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/core/errors/app_exception.dart';
import 'package:dulcegestion_mobile/core/utils/money.dart';
import 'package:dulcegestion_mobile/features/addresses/domain/entities/customer_address.dart';
import 'package:dulcegestion_mobile/features/addresses/presentation/providers/addresses_provider.dart';
import 'package:dulcegestion_mobile/features/branches/domain/entities/branch.dart';
import 'package:dulcegestion_mobile/features/branches/presentation/providers/branches_provider.dart';
import 'package:dulcegestion_mobile/features/cart/domain/entities/cart_item.dart';
import 'package:dulcegestion_mobile/features/cart/presentation/providers/cart_provider.dart';
import 'package:dulcegestion_mobile/features/checkout/data/repositories/checkout_repository.dart';
import 'package:dulcegestion_mobile/features/checkout/domain/entities/quotation.dart';
import 'package:dulcegestion_mobile/features/checkout/presentation/providers/checkout_provider.dart';
import 'package:dulcegestion_mobile/features/checkout/presentation/screens/checkout_screen.dart';
import 'package:dulcegestion_mobile/shared/widgets/commerce/app_commerce_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _CheckoutRepository extends Mock implements CheckoutRepository {}

class _Addresses extends AddressesNotifier {
  @override
  Future<List<CustomerAddress>> build() async => const [];
}

class _Cart extends CartNotifier {
  @override
  CartState build() => const CartState(
        items: [
          CartItem(
            productId: 1,
            name: 'Pastel de prueba',
            unitPrice: Money.fromCentavos(36000),
            quantity: 1,
          ),
        ],
      );
}

void main() {
  testWidgets('Una cotización tardía no reaparece tras cambiar la entrega',
      (tester) async {
    final repository = _CheckoutRepository();
    final pending = Completer<Quotation>();
    when(
      () => repository.requestQuotation(
        modality: 'RECOGIDA',
        paymentMethod: 'MERCADO_PAGO',
        products: any(named: 'products'),
        branchId: 1,
      ),
    ).thenAnswer((_) => pending.future);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cartProvider.overrideWith(_Cart.new),
          checkoutRepositoryProvider.overrideWithValue(repository),
          addressesProvider.overrideWith(_Addresses.new),
          activeBranchProvider.overrideWithValue(
            const Branch(
              id: 1,
              name: 'Sucursal de prueba',
              code: 'TEST',
              address: 'Dirección de prueba',
              city: 'Ciudad de México',
              stateName: 'Ciudad de México',
              active: true,
            ),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const CheckoutScreen()),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Entrega a domicilio'));
    await tester.pumpAndSettle();

    pending.complete(
      Quotation(
        quotationId: 1,
        expiresAt: DateTime.now().add(const Duration(minutes: 10)),
        branchId: 1,
        modality: 'RECOGIDA',
        paymentMethod: 'MERCADO_PAGO',
        items: const [],
        subtotal: const Money.fromCentavos(36000),
        discount: Money.zero,
        shipping: Money.zero,
        total: const Money.fromCentavos(36000),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Registra o selecciona un domicilio para cotizar el envío.'),
      findsOneWidget,
    );
    expect(find.byType(CheckoutSummary), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final alternative in [false, true]) {
    testWidgets('Pago bloqueado con sucursal alternativa activa: $alternative',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 740);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const branch = Branch(
        id: 1,
        name: 'Centro',
        code: 'C',
        address: '',
        city: '',
        stateName: '',
        active: true,
      );
      final other = Branch(
        id: 2,
        name: 'Sur',
        code: 'S',
        address: '',
        city: '',
        stateName: '',
        active: alternative,
      );
      final repository = _CheckoutRepository();
      when(
        () => repository.requestQuotation(
          modality: 'RECOGIDA',
          paymentMethod: any(named: 'paymentMethod'),
          products: any(named: 'products'),
          branchId: 1,
        ),
      ).thenThrow(
        const AppException(
          type: AppErrorType.server,
          message: 'Método no disponible',
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cartProvider.overrideWith(_Cart.new),
            addressesProvider.overrideWith(_Addresses.new),
            checkoutRepositoryProvider.overrideWithValue(repository),
            branchesProvider.overrideWith((_) async => [branch, other]),
            activeBranchProvider.overrideWithValue(branch),
          ],
          child: MaterialApp(
            theme: alternative ? AppTheme.dark : AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2),
              ),
              child: child!,
            ),
            home: const CheckoutScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final change = find.text('Cambiar a entrega a domicilio');
      await tester.scrollUntilVisible(
        change,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Pago no disponible'), findsOneWidget);
      expect(
        find.text('Elegir otra sucursal'),
        alternative ? findsOneWidget : findsNothing,
      );
      expect(find.text('Volver al carrito'), findsOneWidget);
      final container = ProviderScope.containerOf(tester.element(change));
      final items = container.read(cartProvider).items;
      await tester.ensureVisible(change);
      await tester.pumpAndSettle();
      await tester.tap(change);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Registra o selecciona un domicilio para cotizar el envío.',
        ),
        findsOneWidget,
      );
      expect(container.read(cartProvider).items, equals(items));
      expect(tester.takeException(), isNull);
    });
  }
}
