import 'package:dulcegestion_mobile/core/security/idempotency_manager.dart';
import 'package:dulcegestion_mobile/core/storage/secure_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockSecureStorage extends Mock implements SecureStorageService {}

void main() {
  group('IdempotencyManager', () {
    late _MockSecureStorage storage;
    late IdempotencyManager manager;
    String? storedCheckout;

    setUp(() {
      storage = _MockSecureStorage();
      storedCheckout = null;
      when(() => storage.readPendingCheckoutJson())
          .thenAnswer((_) async => storedCheckout);
      when(() => storage.savePendingCheckoutJson(any()))
          .thenAnswer((inv) async {
        storedCheckout = inv.positionalArguments.first as String;
      });
      when(() => storage.clearPendingCheckout()).thenAnswer((_) async {
        storedCheckout = null;
      });
      manager = IdempotencyManager(secureStorage: storage);
    });

    test(
        'conserva la misma llave de idempotencia al reintentar la misma cotización',
        () async {
      final key1 = await manager.getOrCreateCheckoutKey(42);
      final key2 = await manager.getOrCreateCheckoutKey(42);

      expect(key1, equals(key2));
      expect(key1.length, inInclusiveRange(8, 100));
      expect(RegExp(r'^[A-Za-z0-9_.:-]+$').hasMatch(key1), isTrue);

      await manager.clearPendingCheckout();
      final key3 = await manager.getOrCreateCheckoutKey(42);
      expect(key3, isNot(equals(key1)));
    });
  });
}
