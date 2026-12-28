import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/core/utils/money.dart';
import 'package:dulcegestion_mobile/features/addresses/data/repositories/addresses_repository.dart';
import 'package:dulcegestion_mobile/features/addresses/domain/entities/customer_address.dart';
import 'package:dulcegestion_mobile/features/addresses/domain/entities/geo_address.dart';
import 'package:dulcegestion_mobile/features/addresses/presentation/providers/addresses_provider.dart';
import 'package:dulcegestion_mobile/features/addresses/presentation/screens/address_form_screen.dart';
import 'package:dulcegestion_mobile/features/auth/domain/entities/session_profile.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:dulcegestion_mobile/features/cart/domain/entities/cart_item.dart';
import 'package:dulcegestion_mobile/features/cart/presentation/providers/cart_provider.dart';
import 'package:dulcegestion_mobile/features/cart/presentation/screens/cart_screen.dart';
import 'package:dulcegestion_mobile/features/catalog/domain/entities/catalog_models.dart';
import 'package:dulcegestion_mobile/features/catalog/presentation/providers/catalog_provider.dart';
import 'package:dulcegestion_mobile/features/checkout/presentation/widgets/checkout_v5_widgets.dart';
import 'package:dulcegestion_mobile/features/payments/presentation/widgets/purchase_success_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

SessionProfile _profile(int id, {String? phone}) => SessionProfile(
      id: id,
      roleId: 1,
      role: 'CLIENTE',
      firstName: 'Cliente',
      lastName: '$id',
      phone: phone,
      active: true,
      status: 'ACTIVO',
    );

class _SwitchAuth extends AuthNotifier {
  @override
  AuthState build() => AuthState.authenticated(_profile(1), sessionId: 'a');
  void become(AuthState next) => state = next;
}

CustomerAddress _address(int id, int customer, String alias) =>
    CustomerAddress.fromJson({
      'id': id,
      'cliente_id': customer,
      'predeterminada': id == 1,
      'datos': {
        'alias': alias,
        'destinatario': 'Destinatario',
        'telefono': '9990000000',
        'calle': 'Calle $id',
        'exterior': '1',
        'colonia': 'Centro',
        'municipio': 'Municipio',
        'estado': 'Estado',
        'codigo_postal': '24800',
        'latitud': '19.000000',
        'longitud': '-90.000000',
      },
    });

/// Repositorio controlado: cada GET espera a que la prueba lo resuelva.
class _Repo extends AddressesRepository {
  _Repo() : super(Dio());
  final pending = <Completer<List<CustomerAddress>>>[];

  @override
  Future<List<CustomerAddress>> getAddresses() {
    final c = Completer<List<CustomerAddress>>();
    pending.add(c);
    return c.future;
  }
}

const _cake = BranchProduct(
  id: 1,
  sku: 'P1',
  name: 'Pastel de chocolate',
  price: Money.fromCentavos(45000),
  stock: 5,
);

class _Cart extends CartNotifier {
  @override
  CartState build() => const CartState(
        items: [
          CartItem(
            productId: 1,
            name: 'Pastel de chocolate',
            unitPrice: Money.fromCentavos(45000),
            quantity: 1,
            maxStock: 5,
          ),
        ],
      );
}

class _EmptyCart extends CartNotifier {
  @override
  CartState build() => const CartState();
}

void main() {
  group('Aislamiento de domicilios por sesión', () {
    test('A → cerrar sesión → B descarta respuestas pendientes de A', () async {
      final repo = _Repo();
      final container = ProviderContainer(
        overrides: [
          authProvider.overrideWith(_SwitchAuth.new),
          addressesRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(addressesProvider, (_, __) {});
      addTearDown(sub.close);

      // Solicitud de A todavía en vuelo.
      expect(repo.pending, hasLength(1));
      final auth = container.read(authProvider.notifier) as _SwitchAuth;
      auth.become(const AuthState(status: AuthStatus.unauthenticated));
      await Future<void>.delayed(Duration.zero);
      expect(container.read(addressesProvider).valueOrNull, isEmpty);

      auth.become(AuthState.authenticated(_profile(2), sessionId: 'b'));
      await Future<void>.delayed(Duration.zero);
      expect(repo.pending, hasLength(2));

      // Llega tarde la respuesta de A: nunca se muestra a B.
      repo.pending.first.complete([_address(1, 1, 'Casa de A')]);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(addressesProvider).valueOrNull ?? const [],
        isNot(contains(predicate<CustomerAddress>((a) => a.customerId == 1))),
      );

      repo.pending.last.complete([_address(7, 2, 'Casa de B')]);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(addressesProvider).value!.single.alias,
        'Casa de B',
      );
    });

    test('Un refresh iniciado por A no sobrescribe el estado de B', () async {
      final repo = _Repo();
      final container = ProviderContainer(
        overrides: [
          authProvider.overrideWith(_SwitchAuth.new),
          addressesRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(addressesProvider, (_, __) {});
      addTearDown(sub.close);
      repo.pending.single.complete([_address(1, 1, 'Casa de A')]);
      await Future<void>.delayed(Duration.zero);

      final refresh = container.read(addressesProvider.notifier).refresh();
      final auth = container.read(authProvider.notifier) as _SwitchAuth;
      auth.become(AuthState.authenticated(_profile(2), sessionId: 'b'));
      await Future<void>.delayed(Duration.zero);
      repo.pending[1].complete([_address(1, 1, 'Casa de A')]);
      await refresh;
      repo.pending.last.complete(const []);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(addressesProvider).value, isEmpty);
    });
  });

  group('Autocompletado estructurado', () {
    test('No inventa CP inválido y distingue localidad de municipio', () {
      final geo = GeoAddress.fromChannel({
        'label': 'Calle 20, Hecelchakán',
        'lat': 20.17,
        'lon': -90.13,
        'street': 'Calle 20',
        'number': null,
        'neighborhood': 'Centro',
        'locality': 'Hecelchakán',
        'municipality': null,
        'state': 'Campeche',
        'postalCode': '248',
      });
      expect(geo.postalCode, isNull);
      expect(geo.municipality, isNull);
      expect(geo.locality, 'Hecelchakán');
      expect(geo.suggestions.keys, {
        AddressField.street,
        AddressField.neighborhood,
        AddressField.state,
      });
    });

    test('Respeta correcciones manuales y completa campos vacíos', () {
      final fill = mergeAddressSuggestions(
        current: {
          AddressField.street: 'Calle 20 corregida',
          AddressField.neighborhood: '',
        },
        suggestions: {
          AddressField.street: 'Calle 20',
          AddressField.neighborhood: 'Centro',
          AddressField.postalCode: '24800',
        },
        editedByUser: {AddressField.street},
      );
      expect(fill, {
        AddressField.neighborhood: 'Centro',
        AddressField.postalCode: '24800',
      });
    });

    testWidgets('GPS rellena componentes, conserva lo escrito y usa el perfil',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(600, 3200);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const channel = MethodChannel('dulcegestion/delivery_location');
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'getLocation') {
          return {'latitude': 20.17, 'longitude': -90.13, 'accuracy': 12.0};
        }
        return [
          {
            'label': 'Calle 20, Hecelchakán',
            'lat': 20.17,
            'lon': -90.13,
            'street': 'Calle 20',
            'neighborhood': 'Centro',
            'municipality': 'Hecelchakán',
            'state': 'Campeche',
            'postalCode': '24800',
          },
        ];
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(_PhoneAuth.new),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const AddressFormScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nueva dirección'), findsOneWidget);
      expect(find.text('Cliente 3'), findsOneWidget);
      expect(find.text('9811234567'), findsOneWidget);

      // Corrección manual previa de la colonia.
      final colonia = find.widgetWithText(TextField, 'Colonia o barrio');
      await tester.enterText(colonia, 'Barrio de San Francisco');
      await tester.tap(find.text('Usar mi ubicación'));
      await tester.pumpAndSettle();

      expect(calls, ['getLocation', 'reverse']);
      expect(find.text('Calle 20'), findsOneWidget);
      expect(find.text('24800'), findsOneWidget);
      expect(find.text('Barrio de San Francisco'), findsOneWidget);
      expect(find.text('Centro'), findsNothing);
      expect(find.text('Ubicación obtenida'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Ubicación obtenida'), findsNothing);
      // Sin número exterior detectado: se pide, no se inventa.
      expect(find.textContaining('número exterior'), findsWidgets);
    });
  });

  group('Carrito premium', () {
    testWidgets('Vacío muestra el estado minimalista', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cartProvider.overrideWith(_EmptyCart.new),
            branchCatalogProvider.overrideWith((_) async => const []),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const CartScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tu carrito está vacío'), findsOneWidget);
      expect(find.text('Explorar productos'), findsOneWidget);
      expect(find.byIcon(LucideIcons.shoppingCart), findsOneWidget);
    });

    testWidgets('Actualiza cantidad y subtotal con existencias reales',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cartProvider.overrideWith(_Cart.new),
            branchCatalogProvider.overrideWith((_) async => [_cake]),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const CartScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Continuar compra'), findsOneWidget);
      await tester.tap(find.byTooltip('Aumentar cantidad'));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);
      expect(find.textContaining('900.00'), findsOneWidget);
    });
  });

  group('Confirmación exitosa', () {
    Widget host({bool reduce = false}) => MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
            child: child!,
          ),
          home: PurchaseSuccessView(
            orderReference: '000128',
            total: const Money.fromCentavos(62000),
            onViewOrder: () {},
            onHome: () {},
          ),
        );

    Iterable<CustomPaint> glow(WidgetTester tester) => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .where((p) => p.painter.runtimeType.toString() == '_GlowPainter');

    testWidgets('Ilumina en verde una sola vez y vuelve al crema',
        (tester) async {
      await tester.pumpWidget(host());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1300));
      expect(glow(tester), isNotEmpty);
      await tester.pumpAndSettle();
      expect(glow(tester), isEmpty);
      expect(find.text('¡Pedido confirmado!'), findsOneWidget);
      expect(find.text('#000128'), findsOneWidget);
      expect(find.text('Aprobado'), findsOneWidget);

      // Un rebuild no reinicia la animación.
      await tester.pumpWidget(host());
      await tester.pump(const Duration(milliseconds: 600));
      expect(glow(tester), isEmpty);
    });

    testWidgets('Movimiento reducido omite la expansión', (tester) async {
      await tester.pumpWidget(host(reduce: true));
      await tester.pump(const Duration(milliseconds: 900));
      expect(glow(tester), isEmpty);
      expect(find.text('Ver mi pedido'), findsOneWidget);
    });
  });

  testWidgets('El stepper marca los pasos completados', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: CheckoutStepper(current: 2))),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(LucideIcons.check), findsNWidgets(2));
    expect(find.text('3'), findsOneWidget);
  });
}

class _PhoneAuth extends AuthNotifier {
  @override
  AuthState build() =>
      AuthState.authenticated(_profile(3, phone: '9811234567'));
}
