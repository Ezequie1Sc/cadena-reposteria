import 'dart:io';

import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/core/storage/secure_storage_service.dart';
import 'package:dulcegestion_mobile/features/payments/data/commercial_payment.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemorySecureStorage extends SecureStorageService {
  final Map<String, String> _store = {};

  @override
  Future<String?> readReference(String key) async => _store[key];

  @override
  Future<void> writeReference(String key, String? value) async {
    if (value == null) {
      _store.remove(key);
    } else {
      _store[key] = value;
    }
  }
}

void main() {
  group('V3.1.2 PurchaseJournal — multi-intento, aislamiento y migración', () {
    test('migra purchase.v3 a purchase.v4 sin perder operaciones pendientes',
        () async {
      final storage = _MemorySecureStorage();
      final legacyKey =
          'purchase.v3.${Uri.encodeComponent(AppConfig.apiBaseUrl)}.77';
      final legacyRef =
          PurchaseReference.begin(101, 'MERCADO_PAGO', '[]').withIds(order: 55);
      await storage.writeReference(legacyKey, legacyRef.encode());

      final journal = PurchaseJournal(storage, 77);
      final migrated = await journal.read(orderId: 55);

      expect(migrated, isNotNull);
      expect(migrated!.quote, 101);
      expect(migrated.order, 55);
      expect(migrated.key, legacyRef.key);
      expect(migrated.payKey, legacyRef.payKey);
      expect(await storage.readReference(legacyKey), isNull);
      expect((await journal.listAll()).length, 1);
    });

    test('conserva purchase.v3 corrupto sin eliminar registros v4 válidos',
        () async {
      final storage = _MemorySecureStorage();
      final legacyKey =
          'purchase.v3.${Uri.encodeComponent(AppConfig.apiBaseUrl)}.78';
      await storage.writeReference(legacyKey, '{json-corrupto');

      final journal = PurchaseJournal(storage, 78);
      final valid = PurchaseReference.begin(301, 'MERCADO_PAGO', '[]');
      await journal.save(valid);

      expect((await journal.read(quoteId: 301))?.key, valid.key);
      expect(await storage.readReference(legacyKey), '{json-corrupto');
    });

    test('mantiene compras independientes dentro de una misma cuenta',
        () async {
      final storage = _MemorySecureStorage();
      final journal = PurchaseJournal(storage, 88);

      final first =
          PurchaseReference.begin(201, 'MERCADO_PAGO', '[]').withIds(order: 10);
      final second = PurchaseReference.begin(202, 'MERCADO_PAGO', '[]')
          .withIds(order: 11, payment: 901);

      await journal.save(first);
      await journal.save(second);

      expect((await journal.listAll()).length, 2);
      expect((await journal.read(quoteId: 201))?.order, 10);
      expect((await journal.read(orderId: 11))?.payment, 901);
      expect((await journal.read(paymentId: 901))?.quote, 202);
      expect(await journal.read(quoteId: 999), isNull);

      await journal.remove(attemptId: first.attemptId);
      final remaining = await journal.listAll();
      expect(remaining.length, 1);
      expect(remaining.first.order, 11);
    });

    test('aisla completamente intentos entre diferentes cuentas', () async {
      final storage = _MemorySecureStorage();
      final journalA = PurchaseJournal(storage, 1001);
      final journalB = PurchaseJournal(storage, 2002);

      final refA = PurchaseReference.begin(501, 'MERCADO_PAGO', '[]')
          .withIds(order: 5001);
      final refB = PurchaseReference.begin(501, 'MERCADO_PAGO', '[]')
          .withIds(order: 5002);

      await journalA.save(refA);
      await journalB.save(refB);

      expect((await journalA.read(quoteId: 501))?.order, 5001);
      expect((await journalB.read(quoteId: 501))?.order, 5002);
      expect(await journalA.read(orderId: 5002), isNull);
      expect(await journalB.read(orderId: 5001), isNull);

      await journalA.clear();
      expect(await journalA.listAll(), isEmpty);
      expect((await journalB.listAll()).length, 1);
    });

    test('conserva exactamente las claves de idempotencia al actualizar IDs',
        () async {
      final storage = _MemorySecureStorage();
      final journal = PurchaseJournal(storage, 99);
      final original = PurchaseReference.begin(700, 'MERCADO_PAGO', '[]');
      await journal.save(original);

      final withOrder = original.withIds(order: 7001);
      await journal.save(withOrder);

      final withPayment = withOrder.withIds(payment: 8001);
      await journal.save(withPayment);

      final restored = await journal.read(attemptId: original.attemptId);
      expect(restored, isNotNull);
      expect(restored!.key, original.key);
      expect(restored.payKey, original.payKey);
      expect(restored.order, 7001);
      expect(restored.payment, 8001);
    });
  });

  group('V3.1.2 HostedAttempt — 6 acciones V3.5.1, edge cases y URLs', () {
    final futureIso = DateTime.now()
        .toUtc()
        .add(const Duration(minutes: 15))
        .toIso8601String();

    test('maneja las 6 acciones oficiales del backend V3.5.1', () {
      final abrir = HostedAttempt.fromJson({
        'pago_id': 1,
        'estado': 'PENDIENTE',
        'estado_checkout': 'PENDIENTE',
        'estado_pedido': 'PENDIENTE',
        'estado_reserva': 'ACTIVA',
        'checkout_url':
            'https://www.mercadopago.com.mx/checkout/v1/redirect?pref_id=a',
        'vence': futureIso,
        'accion': 'ABRIR_CHECKOUT',
      });
      expect(abrir.checkoutAction, CheckoutAction.abrirCheckout);
      expect(abrir.state, FinancialState.pending);
      expect(abrir.canOpen, isTrue);

      final recuperar = HostedAttempt.fromJson({
        'pago_id': 2,
        'estado': 'PENDIENTE',
        'estado_checkout': 'PENDIENTE',
        'estado_pedido': 'PENDIENTE',
        'estado_reserva': 'ACTIVA',
        'checkout_url':
            'https://www.mercadopago.com/checkout/v1/redirect?pref_id=b',
        'vence': futureIso,
        'accion': 'RECUPERAR_CHECKOUT',
      });
      expect(recuperar.checkoutAction, CheckoutAction.recuperarCheckout);
      expect(recuperar.state, FinancialState.pending);
      expect(recuperar.canOpen, isTrue);

      final consultar = HostedAttempt.fromJson({
        'pago_id': 3,
        'estado': 'EN_PROCESO',
        'estado_checkout': 'PENDIENTE',
        'estado_pedido': 'PENDIENTE',
        'estado_reserva': 'ACTIVA',
        'checkout_url': null,
        'vence': futureIso,
        'accion': 'CONSULTAR',
      });
      expect(consultar.checkoutAction, CheckoutAction.consultar);
      expect(consultar.state, FinancialState.pending);
      expect(consultar.canOpen, isFalse);

      final finalizarOk = HostedAttempt.fromJson({
        'pago_id': 4,
        'estado': 'APROBADO',
        'estado_checkout': 'APROBADO',
        'estado_pedido': 'CONFIRMADO',
        'estado_reserva': 'APLICADA',
        'checkout_url': null,
        'vence': futureIso,
        'accion': 'FINALIZAR',
      });
      expect(finalizarOk.checkoutAction, CheckoutAction.finalizar);
      expect(finalizarOk.state, FinancialState.approved);

      final reservaVencida = HostedAttempt.fromJson({
        'pago_id': 5,
        'estado': 'PENDIENTE',
        'estado_checkout': 'PENDIENTE',
        'estado_pedido': 'CANCELADO',
        'estado_reserva': 'VENCIDA',
        'checkout_url': null,
        'vence': futureIso,
        'accion': 'RESERVA_VENCIDA',
      });
      expect(reservaVencida.checkoutAction, CheckoutAction.reservaVencida);
      expect(reservaVencida.state, FinancialState.expired);
      expect(reservaVencida.canOpen, isFalse);

      final revision = HostedAttempt.fromJson({
        'pago_id': 6,
        'estado': 'APROBADO',
        'estado_checkout': 'APROBADO',
        'estado_pedido': 'PENDIENTE',
        'estado_reserva': 'ACTIVA',
        'checkout_url': null,
        'vence': futureIso,
        'accion': 'REVISION',
      });
      expect(revision.checkoutAction, CheckoutAction.revision);
      expect(revision.state, FinancialState.unconfirmed);
      expect(revision.canOpen, isFalse);
    });

    test('tolera acciones desconocidas o campos ausentes sin lanzar excepción',
        () {
      final unknownAction = HostedAttempt.fromJson({
        'pago_id': 10,
        'estado': 'PENDIENTE',
        'estado_checkout': 'PENDIENTE',
        'vence': futureIso,
        'accion': 'ACCION_FUTURA_NO_CONOCIDA',
      });
      expect(unknownAction.checkoutAction, isNull);
      expect(unknownAction.state, FinancialState.pending);

      final missingFields = HostedAttempt.fromJson({
        'pago_id': 11,
        'vence': futureIso,
      });
      expect(missingFields.status, 'PENDIENTE');
      expect(missingFields.checkoutStatus, 'PENDIENTE');
      expect(missingFields.orderStatus, '');
      expect(missingFields.reservationStatus, '');
      expect(missingFields.state, FinancialState.pending);
    });

    test(
        'pago aprobado con pedido cancelado o reserva vencida nunca es approved',
        () {
      final cancelledOrder = HostedAttempt.fromJson({
        'pago_id': 20,
        'estado': 'APROBADO',
        'estado_checkout': 'APROBADO',
        'estado_pedido': 'CANCELADO',
        'estado_reserva': 'CERRADA',
        'vence': futureIso,
        'accion': 'FINALIZAR',
      });
      expect(cancelledOrder.state, FinancialState.cancelled);

      final expiredReservation = HostedAttempt.fromJson({
        'pago_id': 21,
        'estado': 'APROBADO',
        'estado_checkout': 'APROBADO',
        'estado_pedido': 'CONFIRMADO',
        'estado_reserva': 'VENCIDA',
        'vence': futureIso,
        'accion': 'FINALIZAR',
      });
      expect(expiredReservation.state, FinancialState.expired);
    });

    test('MainActivity.kt y Dart comparten exactamente las mismas autoridades MP',
        () {
      expect(
        HostedAttempt.allowedMercadoPagoHosts,
        equals({'www.mercadopago.com.mx', 'www.mercadopago.com'}),
      );
      final kotlinSource = File(
        'android/app/src/main/kotlin/com/dulcegestion/mobile/MainActivity.kt',
      ).readAsStringSync();
      expect(kotlinSource, contains('"www.mercadopago.com.mx"'));
      expect(kotlinSource, contains('"www.mercadopago.com"'));
      expect(kotlinSource, isNot(contains('"sandbox.mercadopago.com.mx"')));
      expect(kotlinSource, isNot(contains('"sandbox.mercadopago.com"')));
      expect(kotlinSource, isNot(contains('"mercadopago.com.mx"')));
    });
  });
}
