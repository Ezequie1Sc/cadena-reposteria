import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/core/utils/money.dart';
import 'package:dulcegestion_mobile/features/addresses/presentation/screens/address_form_screen.dart';
import 'package:dulcegestion_mobile/features/cart/domain/entities/cart_item.dart';
import 'package:dulcegestion_mobile/features/cart/presentation/providers/cart_provider.dart';
import 'package:dulcegestion_mobile/features/cart/presentation/screens/cart_screen.dart';
import 'package:dulcegestion_mobile/features/catalog/domain/entities/catalog_models.dart';
import 'package:dulcegestion_mobile/features/catalog/presentation/providers/catalog_provider.dart';
import 'package:dulcegestion_mobile/shared/widgets/feedback/app_toast.dart';
import 'package:dulcegestion_mobile/shared/widgets/cards/app_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _product = BranchProduct(
  id: 1,
  sku: 'TEST',
  name: 'Tarta con un nombre largo para validar el diseño',
  price: Money.fromCentavos(18000),
  stock: 2,
);

class _Cart extends CartNotifier {
  @override
  CartState build() => const CartState(
        items: [
          CartItem(
            productId: 1,
            name: 'Tarta con un nombre largo para validar el diseño',
            unitPrice: Money.fromCentavos(16000),
            quantity: 2,
          ),
        ],
      );
}

void main() {
  test('El carrito limita incrementos al stock y permite reducir', () async {
    final container = ProviderContainer(
      overrides: [cartProvider.overrideWith(_Cart.new)],
    );
    addTearDown(container.dispose);
    final cart = container.read(cartProvider.notifier);
    expect(await cart.addProduct(_product), isFalse);
    await cart.updateQuantity(1, 1, stockLimit: 2);
    expect(await cart.addProduct(_product), isTrue);
    expect(container.read(cartProvider).subtotal.centavos, 36000);
    await cart.updateQuantity(1, 3, stockLimit: 2);
    expect(container.read(cartProvider).totalUnits, 2);
  });

  for (final (index, width)
      in [320, 360, 390, 412, 430, 600, 840, 1024].indexed) {
    testWidgets('Carrito conserva su acción a $width dp', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width.toDouble(), index == 6 ? 390 : 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            branchCatalogProvider.overrideWith((_) async => [_product]),
            cartProvider.overrideWith(_Cart.new),
          ],
          child: MaterialApp(
            theme: index.isEven ? AppTheme.light : AppTheme.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: const CartScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Continuar compra').hitTestable(), findsOneWidget);
      expect(find.text('Precio actualizado'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Avisos inferiores deduplicados conservan acción y errores',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    late BuildContext source;
    var usedAction = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          bottomNavigationBar: const SizedBox(height: 60, key: ValueKey('nav')),
          body: Builder(
            builder: (context) {
              source = context;
              return const TextField();
            },
          ),
        ),
      ),
    );
    void confirm() => AppToast.show(
          source,
          type: AppToastType.success,
          title: 'Agregado',
          actionLabel: 'Ver carrito',
          onAction: () => usedAction = true,
        );
    confirm();
    confirm();
    await tester.pumpAndSettle();
    final bar = find.byType(SnackBar);
    expect(bar, findsOneWidget);
    expect(
      tester.getBottomLeft(bar).dy,
      lessThanOrEqualTo(
        tester.getTopLeft(find.byKey(const ValueKey('nav'))).dy,
      ),
    );
    await tester.tap(find.text('Ver carrito'));
    await tester.pumpAndSettle();
    expect(usedAction, isTrue);
    expect(bar, findsNothing);
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    AppToast.error(source, 'Sin conexión', 'Revisa tu conexión.');
    confirm();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Sin conexión'), findsOneWidget);
    expect(find.text('Agregado'), findsNothing);
    expect(tester.getBottomLeft(bar).dy, lessThanOrEqualTo(360));
  });

  testWidgets(
      'Agregar muestra confirmación sin cambiar el tamaño de la tarjeta',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              height: 220,
              child: ProductCard(
                name: _product.name,
                price: _product.price,
                imageUrl: null,
                isFavorite: false,
                onTap: () {},
                onToggleFavorite: () async {},
                onAddToCart: () async => true,
              ),
            ),
          ),
        ),
      ),
    );
    final add = find.byTooltip('Agregar al carrito');
    final initialSize = tester.getSize(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.byIcon(LucideIcons.check), findsOneWidget);
    expect(tester.getSize(add), initialSize);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byIcon(LucideIcons.plus), findsOneWidget);
  });

  for (final reason in ['denied', 'permanent', 'disabled', 'timeout']) {
    testWidgets('GPS opcional conserva el formulario tras $reason',
        (tester) async {
      const channel = MethodChannel('dulcegestion/delivery_location');
      final messenger = tester.binding.defaultBinaryMessenger;
      var requests = 0;
      messenger.setMockMethodCallHandler(channel, (_) async {
        requests++;
        throw PlatformException(code: reason);
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: AddressFormScreen())),
      );
      await tester.pumpAndSettle();
      expect(requests, 0);
      final location = find.text('Usar mi ubicación');
      await tester.scrollUntilVisible(
        location,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(location);
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(
        find.textContaining('manualmente').evaluate().isNotEmpty,
        reason != 'timeout',
      );
      expect(
        find.text('Abrir configuración'),
        reason == 'permanent' || reason == 'disabled'
            ? findsOneWidget
            : findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('La ubicación aproximada rellena el punto y pide revisarlo',
      (tester) async {
    const channel = MethodChannel('dulcegestion/delivery_location');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => <String, Object>{
        'latitude': 19.7,
        'longitude': -90.5,
        'approximate': true,
      },
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: AddressFormScreen(startLocation: true)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('Ubicación aproximada'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Ajustar ubicación'), findsOneWidget);
    expect(find.text('Coordenadas del punto de entrega'), findsNothing);
  });
}
