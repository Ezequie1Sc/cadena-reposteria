import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dulcegestion_mobile/app/router/app_router.dart';
import 'package:dulcegestion_mobile/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:dulcegestion_mobile/core/errors/app_exception.dart';
import 'package:dulcegestion_mobile/core/storage/secure_storage_service.dart';
import 'package:dulcegestion_mobile/features/auth/domain/entities/session_profile.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:dulcegestion_mobile/features/orders/data/repositories/orders_repository.dart';
import 'package:dulcegestion_mobile/shared/providers/core_providers.dart';
import 'package:dulcegestion_mobile/features/orders/domain/entities/order_tracking.dart';
import 'package:dulcegestion_mobile/features/orders/presentation/providers/orders_provider.dart';
import 'package:dulcegestion_mobile/features/orders/presentation/screens/orders_screen.dart';
import 'package:dulcegestion_mobile/features/payments/data/commercial_payment.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/core/utils/money.dart';
import 'package:dulcegestion_mobile/features/addresses/domain/entities/customer_address.dart';
import 'package:dulcegestion_mobile/features/addresses/presentation/providers/addresses_provider.dart';
import 'package:dulcegestion_mobile/features/branches/domain/entities/branch.dart';
import 'package:dulcegestion_mobile/features/branches/presentation/providers/branches_provider.dart';
import 'package:dulcegestion_mobile/features/cart/domain/entities/cart_item.dart';
import 'package:dulcegestion_mobile/features/cart/presentation/providers/cart_provider.dart';
import 'package:dulcegestion_mobile/features/catalog/domain/entities/catalog_models.dart';
import 'package:dulcegestion_mobile/features/catalog/presentation/providers/catalog_provider.dart';
import 'package:dulcegestion_mobile/features/checkout/data/repositories/checkout_repository.dart';
import 'package:dulcegestion_mobile/features/checkout/domain/entities/quotation.dart';
import 'package:dulcegestion_mobile/features/checkout/presentation/providers/checkout_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

const _branch = Branch(
  id: 1,
  name: 'Sucursal Centro',
  code: 'TEST',
  address: 'Calle de prueba 12',
  city: 'Campeche',
  stateName: 'Campeche',
  active: true,
);

class _Repository extends Mock implements CheckoutRepository {}

class _Cart extends CartNotifier {
  @override
  CartState build() => const CartState(
        items: [
          CartItem(
            productId: 1,
            name: 'Pan de vainilla',
            unitPrice: Money.fromCentavos(18000),
            quantity: 2,
          ),
        ],
      );
}

class _Addresses extends AddressesNotifier {
  @override
  Future<List<CustomerAddress>> build() async => const [
        CustomerAddress(
          id: 1,
          customerId: 1,
          alias: 'Casa',
          recipient: 'Cliente de prueba',
          phone: '0000000000',
          street: 'Calle de prueba',
          exteriorNumber: '12',
          neighborhood: 'Centro',
          municipality: 'Campeche',
          stateName: 'Campeche',
          postalCode: '24000',
          latitude: 19,
          longitude: -90,
          isDefault: true,
        ),
      ];
}

class _Storage extends Fake implements SecureStorageService {
  final entries = <String, String>{};
  @override
  Future<String?> readReference(String key) async => entries[key];
  @override
  Future<void> writeReference(String key, String? value) async {
    if (value == null) {
      entries.remove(key);
    } else {
      entries[key] = value;
    }
  }
}

class _Orders extends Mock implements OrdersRepository {}

class _Auth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.authenticated(
        SessionProfile(
          id: 8,
          roleId: 1,
          role: 'CLIENTE',
          firstName: 'Cliente',
          lastName: 'Prueba',
          active: true,
          status: 'ACTIVO',
        ),
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json'))
            as List<dynamic>;
    for (final entry in manifest.cast<Map<String, dynamic>>()) {
      final loader = FontLoader(entry['family'] as String);
      for (final face
          in (entry['fonts'] as List<dynamic>).cast<Map<String, dynamic>>()) {
        loader.addFont(rootBundle.load(face['asset'] as String));
      }
      await loader.load();
    }
  });
  for (final dark in [false, true]) {
    testWidgets(
        'Rutas comerciales, cancelación y conciliación en tema ${dark ? "oscuro" : "claro"}',
        (tester) async {
      const export = bool.fromEnvironment('DG_CAPTURE_V31');
      await initializeDateFormatting('es_MX');
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _Repository();
      bool disabled = false;
      when(
        () => repository.requestQuotation(
          modality: 'RECOGIDA',
          paymentMethod: 'MERCADO_PAGO',
          products: any(named: 'products'),
          branchId: 1,
        ),
      ).thenAnswer((_) async {
        if (disabled) {
          throw const AppException(
            type: AppErrorType.conflict,
            message: 'Mercado Pago deshabilitado',
          );
        }
        return Quotation(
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
        );
      });

      final orders = _Orders();
      final storage = _Storage();
      const prefs = SharedPreferences.getInstance;
      SharedPreferences.setMockInitialValues({});
      const product = BranchProduct(
        id: 1,
        sku: 'F1',
        name: 'Pan de vainilla',
        description: 'Pieza individual de vainilla.',
        price: Money.fromCentavos(18000),
        stock: 4,
      );
      const second = BranchProduct(
        id: 2,
        sku: 'F2',
        name: 'Tarta de limón',
        price: Money.fromCentavos(12500),
        stock: 2,
      );
      String payment = 'PENDIENTE';
      OrderTracking row([int id = 17]) => OrderTracking.fromJson({
            'pedido_id': id,
            'folio': 'DG-MOVIL-20261207-CENTRO-00012457',
            'sucursal_id': 1,
            'estado': 'RECIBIDO',
            'metodo': 'MERCADO_PAGO',
            'estado_pago': payment,
            'total': '360.00',
            'subtotal': '360.00',
            'historial': [
              {'estado': 'RECIBIDO', 'created_at': '2026-12-07T10:00:00Z'},
            ],
          });
      when(() => orders.getMobileOrders(activeOnly: true))
          .thenAnswer((_) async => [row()]);
      when(() => orders.getMobileOrders(activeOnly: false))
          .thenAnswer((_) async => []);
      when(() => orders.cancelOrder(17))
          .thenAnswer((_) async => DateTime.utc(2026, 12, 7, 11));
      when(() => orders.getOrderTracking(18)).thenAnswer((_) async => row(18));
      when(() => orders.getOrderTracking(17)).thenAnswer((_) async => row());
      Completer<HostedAttempt>? waiting;
      when(() => repository.checkoutPro(18, payment: 9)).thenAnswer(
        (_) async =>
            waiting?.future ??
            Future.value(
              HostedAttempt(
                9,
                payment,
                payment,
                DateTime.utc(2030),
                null,
                action: payment == 'PENDIENTE' ? 'CONSULTAR' : 'FINALIZAR',
                orderStatus: payment == 'APROBADO' ? 'CONFIRMADO' : 'PENDIENTE',
                reservationStatus:
                    payment == 'APROBADO' ? 'APLICADA' : 'ACTIVA',
              ),
            ),
      );
      final container = ProviderContainer(
        overrides: [
          authProvider.overrideWith(_Auth.new),
          secureStorageServiceProvider.overrideWithValue(storage),
          sharedPreferencesProvider.overrideWithValue(await prefs()),
          cartProvider.overrideWith(_Cart.new),
          addressesProvider.overrideWith(_Addresses.new),
          activeBranchProvider.overrideWithValue(_branch),
          branchesProvider.overrideWith((_) async => [_branch]),
          categoriesProvider.overrideWith(
            (_) async => [const CategoryItem(id: 1, name: 'Pan dulce')],
          ),
          branchCatalogProvider.overrideWith((_) async => [product, second]),
          productDetailProvider(1).overrideWith((_) async => product),
          checkoutRepositoryProvider.overrideWithValue(repository),
          ordersRepositoryProvider.overrideWithValue(orders),
        ],
      );
      addTearDown(container.dispose);
      const channel = MethodChannel('dulcegestion/delivery_location');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
          (call) async {
        if (call.method == 'getLocation') {
          throw PlatformException(code: 'denied');
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      final router = container.read(routerProvider);
      final boundaryKey = GlobalKey();
      final output = Directory('docs/evidence/v3.2.3-fixtures');
      if (export) await tester.runAsync(() => output.create(recursive: true));
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(
              debugShowCheckedModeBanner: false,
              theme: dark ? AppTheme.dark : AppTheme.light,
              routerConfig: router,
            ),
          ),
        ),
      );
      Future<void> settle() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
      }

      await settle();
      for (final asset in [
        'assets/banners/banner_new_cake.webp',
        'assets/mascot/mascot_avatar.webp',
      ]) {
        await tester.runAsync(
          () => precacheImage(
            AssetImage(asset),
            tester.element(find.byType(Scaffold).first),
          ).timeout(const Duration(seconds: 3)),
        );
      }
      Future<void> go(String path) async {
        router.go(path);
        await settle();
        expect(router.routerDelegate.currentConfiguration.uri.path, path);
      }

      final mode = dark ? 'oscuro' : 'claro';
      Future<void> save(String name) async {
        await tester.pump();
        expect(tester.takeException(), isNull, reason: name);
        if (!export) return;
        final boundary = boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1.5);
          try {
            final bytes =
                await image.toByteData(format: ui.ImageByteFormat.png);
            await File('${output.path}/fixture-$name-$mode.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
      }

      await go('/home');
      await save('inicio');
      await tester.tap(find.byTooltip('Favoritos'));
      await settle();
      await save('favoritos-vacio');
      router.pop();
      await settle();
      await container.read(favoritesProvider.notifier).toggle(1);
      await tester.tap(find.byTooltip('Favoritos'));
      await settle();
      await save('favoritos');
      router.pop();
      await settle();
      await tester.tap(find.text('Productos').last);
      await settle();
      await save('catalogo');
      await tester.tap(find.text('Ordenar'));
      await settle();
      await save('filtros');
      router.pop();
      await settle();
      await tester.tap(find.text('Pan de vainilla').first);
      await settle();
      expect(find.byTooltip('Regresar'), findsOneWidget);
      await save('detalle');
      router.pop();
      await settle();
      await go('/cart');
      await save('carrito');
      await tester.tap(find.text('Continuar compra'));
      await settle();
      await save('checkout');
      // Paso 1 (Entrega) → Paso 2 (Pago) en una pantalla dedicada.
      await tester.tap(find.text('Continuar'));
      await settle();
      expect(find.text('Método de pago'), findsOneWidget);
      await save('metodos');
      await settle();
      await go('/cart');
      disabled = true;
      await go('/checkout');
      await save('retiro-sin-metodos');
      expect(find.text('Reintentar'), findsNothing);
      await go('/branches');
      await save('sucursales');
      await go('/addresses');
      await save('domicilios');
      await go('/addresses/form');
      await save('direccion-manual');
      final location = find.text('Usar mi ubicación');
      for (var i = 0; i < 7 && location.hitTestable().evaluate().isEmpty; i++) {
        await tester.dragFrom(const Offset(300, 660), const Offset(0, -280));
        await settle();
      }
      await tester.tap(location);
      await settle();
      await save('ubicacion-rechazada');
      await go('/profile');
      await save('perfil');
      await go('/notifications');
      await save('notificaciones-vacio');
      await go('/orders');
      await save('pedidos');
      await tester.tap(find.byType(OrderSummaryCard));
      await settle();
      await save('seguimiento');
      final cancel = find.text('Cancelar pedido');
      for (var i = 0; i < 8 && cancel.hitTestable().evaluate().isEmpty; i++) {
        await tester.dragFrom(const Offset(300, 660), const Offset(0, -280));
        await settle();
      }
      await tester.tap(cancel);
      await settle();
      await save('confirmar-cancelacion');
      await tester.tap(find.text('Sí, cancelar'));
      await settle();
      expect(find.text('Cancelar pedido'), findsNothing);
      expect(
        container.read(orderTrackingProvider(17)).requireValue.status,
        'CANCELADO',
      );
      expect(await container.read(activeOrdersProvider.future), isEmpty);
      expect(
        (await container.read(pastOrdersProvider.future)).single.status,
        'CANCELADO',
      );
      await go('/orders');
      await go('/orders/17');
      await save('pedido-cancelado');
      await go('/notifications');
      await save('notificaciones');
      final journal = container.read(purchaseJournalProvider(8));
      for (final status in ['PENDIENTE', 'APROBADO', 'RECHAZADO']) {
        await go('/orders');
        payment = status;
        waiting = Completer<HostedAttempt>();
        await journal.save(
          PurchaseReference.begin(21, 'MERCADO_PAGO', '')
              .withIds(order: 18, payment: 9),
        );
        await go('/payments/current');
        await save('verificando');
        waiting.complete(
          HostedAttempt(
            9,
            status,
            status,
            DateTime.utc(2030),
            null,
            action: status == 'PENDIENTE' ? 'CONSULTAR' : 'FINALIZAR',
            orderStatus: status == 'APROBADO' ? 'CONFIRMADO' : 'PENDIENTE',
            reservationStatus: status == 'APROBADO' ? 'APLICADA' : 'ACTIVA',
          ),
        );
        await settle();
        await tester.pump(const Duration(seconds: 3));
        await tester.pump();
        final label = switch (status) {
          'APROBADO' => '¡Pedido confirmado!',
          'RECHAZADO' => 'Pago rechazado',
          _ => 'Pago pendiente'
        };
        expect(find.text(label), findsOneWidget);
        await save(status.toLowerCase());
        await journal.clear();
        waiting = null;
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }
}
