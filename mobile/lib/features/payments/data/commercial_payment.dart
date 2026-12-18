import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../../core/config/app_config.dart';
import '../../../core/storage/secure_storage_service.dart';

enum FinancialState {
  checking,
  pending,
  unconfirmed,
  launchFailed,
  approved,
  rejected,
  cancelled,
  expired,
}

/// Resultado real de lanzamiento externo de Mercado Pago Checkout Pro.
class PaymentLaunchResult {
  const PaymentLaunchResult({
    required this.launched,
    this.mode,
    this.errorCode,
    this.errorMessage,
  });

  final bool launched;
  final String? mode;
  final String? errorCode;
  final String? errorMessage;
}

/// Diagnóstico sanitizado de Checkout Pro: nunca registra tokens, cabeceras
/// Authorization ni parámetros sensibles de URL.
class PaymentDiagnostics {
  const PaymentDiagnostics._();

  static void logEvent(
    String stage, {
    int? orderId,
    int? paymentId,
    int? httpStatus,
    bool? hasCheckoutUrl,
    String? checkoutHost,
    String? financialStatus,
    String? checkoutStatus,
    String? launchMode,
    bool? launched,
    String? errorCode,
  }) {
    if (!kDebugMode) return;
    final details = <String>[
      if (orderId != null) 'order=$orderId',
      if (paymentId != null) 'pago=$paymentId',
      if (httpStatus != null) 'http=$httpStatus',
      if (hasCheckoutUrl != null) 'url_ok=$hasCheckoutUrl',
      if (checkoutHost != null) 'host=$checkoutHost',
      if (financialStatus != null) 'estado=$financialStatus',
      if (checkoutStatus != null) 'checkout=$checkoutStatus',
      if (launchMode != null) 'mode=$launchMode',
      if (launched != null) 'launched=$launched',
      if (errorCode != null) 'err=$errorCode',
    ].join(' ');
    debugPrint(
      '[DG-CheckoutPro] $stage${details.isEmpty ? '' : ' | $details'}',
    );
  }
}

/// Acciones oficiales emitidas por `CheckoutResponse.accion` en FastAPI V3.5.1.
enum CheckoutAction {
  abrirCheckout('ABRIR_CHECKOUT'),
  recuperarCheckout('RECUPERAR_CHECKOUT'),
  consultar('CONSULTAR'),
  finalizar('FINALIZAR'),
  reservaVencida('RESERVA_VENCIDA'),
  revision('REVISION');

  const CheckoutAction(this.wireValue);
  final String wireValue;

  static CheckoutAction? tryParse(String? raw) {
    final normalized = (raw ?? '').trim().toUpperCase();
    for (final value in CheckoutAction.values) {
      if (value.wireValue == normalized) return value;
    }
    return null;
  }
}

/// Argumentos tipados para navegar a `PurchaseScreen` apuntando a un intento
/// específico sin mezclar operaciones históricas.
class PurchaseRouteArgs {
  const PurchaseRouteArgs({
    this.attemptId,
    this.orderId,
    this.start = false,
  });

  final String? attemptId;
  final int? orderId;
  final bool start;
}

class HostedAttempt {
  const HostedAttempt(
    this.id,
    this.status,
    this.checkoutStatus,
    this.expires,
    this.url, {
    this.rawUrlProvided = false,
    this.action = '',
    this.orderStatus = '',
    this.reservationStatus = '',
  });

  factory HostedAttempt.fromJson(Map<String, dynamic> data) {
    final rawUrl = data['checkout_url'] as String?;
    return HostedAttempt(
      (data['pago_id'] as num).toInt(),
      data['estado'] as String? ?? 'PENDIENTE',
      data['estado_checkout'] as String? ?? 'PENDIENTE',
      DateTime.parse(data['vence'] as String),
      authorizedUrl(rawUrl),
      rawUrlProvided: rawUrl != null && rawUrl.trim().isNotEmpty,
      action: (data['accion'] as String? ?? '').trim(),
      orderStatus: (data['estado_pedido'] as String? ?? '').trim(),
      reservationStatus: (data['estado_reserva'] as String? ?? '').trim(),
    );
  }

  final int id;
  final String status;
  final String checkoutStatus;
  final DateTime expires;
  final Uri? url;
  final bool rawUrlProvided;
  final String action;
  final String orderStatus;
  final String reservationStatus;

  CheckoutAction? get checkoutAction => CheckoutAction.tryParse(action);
  String get normalizedOrderStatus => orderStatus.trim().toUpperCase();
  String get normalizedReservationStatus =>
      reservationStatus.trim().toUpperCase();

  /// Lista estricta de hosts HTTPS oficiales de Mercado Pago Checkout Pro
  /// alineada exactamente con el contrato del backend FastAPI V3.5.1.
  static const Set<String> allowedMercadoPagoHosts = {
    'www.mercadopago.com.mx',
    'www.mercadopago.com',
  };

  static Uri? authorizedUrl(String? value) {
    final uri = Uri.tryParse((value ?? '').trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        !allowedMercadoPagoHosts.contains(uri.host.toLowerCase()) ||
        uri.path.length < 2) {
      return null;
    }
    return uri;
  }

  FinancialState get state {
    final normalizedStatus = status.toUpperCase();
    final normalizedCheckout = checkoutStatus.toUpperCase();
    final officialAction = checkoutAction;

    if (officialAction != null) {
      switch (officialAction) {
        case CheckoutAction.abrirCheckout:
        case CheckoutAction.recuperarCheckout:
        case CheckoutAction.consultar:
          return FinancialState.pending;
        case CheckoutAction.reservaVencida:
          return FinancialState.expired;
        case CheckoutAction.revision:
          return FinancialState.unconfirmed;
        case CheckoutAction.finalizar:
          final orderCancelled = normalizedOrderStatus == 'CANCELADO';
          final reservationExpired = normalizedReservationStatus == 'VENCIDA';
          if (normalizedStatus == 'APROBADO' &&
              normalizedCheckout == 'APROBADO' &&
              normalizedOrderStatus == 'CONFIRMADO' &&
              normalizedReservationStatus == 'APLICADA') {
            return FinancialState.approved;
          }
          if (normalizedStatus == 'RECHAZADO' ||
              normalizedCheckout == 'RECHAZADO') {
            return FinancialState.rejected;
          }
          if (normalizedStatus == 'CANCELADO' || orderCancelled) {
            return FinancialState.cancelled;
          }
          if (normalizedStatus == 'VENCIDO' || reservationExpired) {
            return FinancialState.expired;
          }
          return FinancialState.unconfirmed;
      }
    }

    if (normalizedStatus == 'APROBADO' && normalizedCheckout == 'APROBADO') {
      return FinancialState.unconfirmed;
    }
    if (normalizedStatus == 'RECHAZADO' && normalizedCheckout == 'RECHAZADO') {
      return FinancialState.rejected;
    }
    if (normalizedStatus == 'CANCELADO') {
      return FinancialState.cancelled;
    }
    if (normalizedStatus == 'VENCIDO') {
      return FinancialState.expired;
    }
    if (normalizedStatus == 'PENDIENTE' || normalizedStatus == 'EN_PROCESO') {
      return FinancialState.pending;
    }
    return FinancialState.unconfirmed;
  }

  bool get canOpen {
    final notExpired = expires.toUtc().isAfter(DateTime.now().toUtc());
    if (url == null || !notExpired) return false;
    final officialAction = checkoutAction;
    if (officialAction != null) {
      return (officialAction == CheckoutAction.abrirCheckout ||
              officialAction == CheckoutAction.recuperarCheckout) &&
          normalizedReservationStatus != 'VENCIDA';
    }
    return (status == 'PENDIENTE' || status == 'EN_PROCESO') &&
        (checkoutStatus == 'PENDIENTE' || checkoutStatus == 'EN_PROCESO');
  }

  Future<PaymentLaunchResult> open({
    MethodChannel channel = const MethodChannel('dulcegestion/checkout'),
  }) async {
    if (!canOpen || url == null) {
      return const PaymentLaunchResult(
        launched: false,
        errorCode: 'unavailable_url',
        errorMessage:
            'El enlace de Mercado Pago no está disponible o ya venció.',
      );
    }
    try {
      final raw = await channel.invokeMethod<dynamic>('open', url.toString());
      if (raw is Map) {
        final ok = raw['launched'] == true;
        final mode = raw['mode']?.toString();
        return PaymentLaunchResult(
          launched: ok,
          mode: mode,
          errorCode: ok ? null : 'launch_rejected',
          errorMessage: ok
              ? null
              : 'No se pudo abrir la ventana de pago de Mercado Pago.',
        );
      }
      // Compatibilidad con canales simplificados que resuelven `null` al abrir con éxito.
      return const PaymentLaunchResult(
        launched: true,
        mode: 'external_browser',
      );
    } on PlatformException catch (e) {
      return PaymentLaunchResult(
        launched: false,
        errorCode: e.code,
        errorMessage: e.message ??
            'No encontramos un navegador compatible para abrir Mercado Pago.',
      );
    } on MissingPluginException {
      return const PaymentLaunchResult(
        launched: false,
        errorCode: 'missing_plugin',
        errorMessage:
            'El navegador de pagos no está disponible en esta plataforma.',
      );
    } catch (_) {
      return const PaymentLaunchResult(
        launched: false,
        errorCode: 'launch_failed',
        errorMessage: 'No fue posible abrir Mercado Pago en este dispositivo.',
      );
    }
  }
}

/// Configuración pública del destinatario autorizada al compilar para el negocio.
/// El concepto puede contener {pedido}, que se sustituye solo tras crear el pedido.
class TransferInstructions {
  const TransferInstructions(
    this.bank,
    this.beneficiary,
    this.clabe,
    this.concept,
  );
  static const configured = TransferInstructions(
    String.fromEnvironment('SPEI_BANK'),
    String.fromEnvironment('SPEI_BENEFICIARY'),
    String.fromEnvironment('SPEI_CLABE'),
    String.fromEnvironment('SPEI_CONCEPT'),
  );
  final String bank, beneficiary, clabe, concept;
  bool get valid {
    if (bank.trim().isEmpty ||
        beneficiary.trim().isEmpty ||
        concept.trim().isEmpty ||
        !RegExp(r'^[0-9]{18}$').hasMatch(clabe) ||
        RegExp(r'^(.)\1+$').hasMatch(clabe)) {
      return false;
    }
    const weights = [3, 7, 1];
    var sum = 0;
    for (var i = 0; i < 17; i++) {
      sum += (int.parse(clabe[i]) * weights[i % 3]) % 10;
    }
    return (10 - sum % 10) % 10 == int.parse(clabe[17]);
  }

  String conceptFor(int order) =>
      concept.replaceAll('{pedido}', order.toString());
}

enum PurchaseMode { checkoutPro, newCard, savedCard, spei, delivery }

/// Referencia anterior que corresponde a una compra nueva, y referencias
/// concluidas que deben descartarse.
typedef PreviousPurchase = ({
  PurchaseReference? reference,
  List<PurchaseReference> stale,
});

/// Decide si una compra nueva debe retomar una referencia anterior.
///
/// - Misma cotización, o mismo carrito sin pedido confirmado: se retoma
///   (la confirmación es idempotente con la misma llave).
/// - Referencia nativa con pedido: se retoma solo si [hasPendingPayment]
///   confirma una operación financiera pendiente para ese pedido. Si no, la
///   compra anterior concluyó y no debe impedir abrir el formulario de
///   tarjeta para la compra nueva: se marca para descartarse.
Future<PreviousPurchase> findPreviousPurchase({
  required List<PurchaseReference> entries,
  required int quote,
  required String cart,
  required Future<bool> Function(int order) hasPendingPayment,
}) async {
  final stale = <PurchaseReference>[];
  for (final e in entries) {
    if (e.quote != quote &&
        !(e.cart == cart && (e.order == null || e.native))) {
      continue;
    }
    if (e.native && e.order != null && !await hasPendingPayment(e.order!)) {
      stale.add(e);
      continue;
    }
    return (reference: e, stale: stale);
  }
  return (reference: null, stale: stale);
}

/// Referencia para consultar o volver a pagar un pedido ya creado. Si se
/// perdió, se reconstruye con el modo correcto: un pedido con intención
/// nativa pendiente se recupera como tarjeta nueva, nunca como Checkout Pro.
Future<PurchaseReference> referenceForOrder(
  PurchaseJournal journal,
  int order, {
  required bool native,
}) async {
  final existing = await journal.read(orderId: order);
  if (existing != null) return existing;
  final created = PurchaseReference.begin(
    0,
    'MERCADO_PAGO',
    '',
    mode: native ? PurchaseMode.newCard : null,
  ).withIds(order: order);
  await journal.save(created);
  return created;
}

class PurchaseReference {
  final PurchaseMode? mode;
  final String? cardId;
  bool get native =>
      mode == PurchaseMode.newCard || mode == PurchaseMode.savedCard;
  PurchaseMode get effectiveMode =>
      mode ??
      switch (method) {
        'MERCADO_PAGO' => PurchaseMode.checkoutPro,
        'SPEI' => PurchaseMode.spei,
        'CONTRA_ENTREGA' => PurchaseMode.delivery,
        _ => throw const FormatException(),
      };
  const PurchaseReference({
    this.mode,
    this.cardId,
    required this.quote,
    required this.method,
    required this.key,
    required this.payKey,
    required this.cart,
    this.order,
    this.payment,
    this.updatedAt,
  });

  factory PurchaseReference.begin(
    int quote,
    String method,
    String cart, {
    PurchaseMode? mode,
    String? cardId,
  }) =>
      PurchaseReference(
        mode: mode,
        cardId: cardId,
        quote: quote,
        method: method,
        key: const Uuid().v4(),
        payKey: const Uuid().v4(),
        cart: cart,
        updatedAt: DateTime.now().toUtc(),
      );

  final int quote;
  final String method, key, payKey, cart;
  final int? order, payment;
  final DateTime? updatedAt;

  String get attemptId => key;

  PurchaseReference withIds({int? order, int? payment, String? cart}) =>
      PurchaseReference(
        mode: mode,
        cardId: cardId,
        quote: quote,
        method: method,
        key: key,
        payKey: payKey,
        cart: cart ?? this.cart,
        order: order ?? this.order,
        payment: payment ?? this.payment,
        updatedAt: DateTime.now().toUtc(),
      );

  Map<String, dynamic> toJson() => {
        'mode': effectiveMode.name,
        if (cardId != null) 'cardId': cardId,
        'quote': quote,
        'method': method,
        'key': key,
        'payKey': payKey,
        'order': order,
        'payment': payment,
        'cart': cart,
        'updatedAt': (updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
      };

  String encode() => jsonEncode(toJson());

  factory PurchaseReference.fromJson(Map<String, dynamic> d) {
    final rawUpdated = d['updatedAt'] as String?;
    return PurchaseReference(
      mode: d.containsKey('mode')
          ? PurchaseMode.values.byName(d['mode'] as String)
          : null,
      cardId: d['cardId'] as String?,
      quote: (d['quote'] as num).toInt(),
      method: d['method'] as String,
      key: d['key'] as String,
      payKey: d['payKey'] as String,
      cart: d['cart'] as String? ?? '',
      order: (d['order'] as num?)?.toInt(),
      payment: (d['payment'] as num?)?.toInt(),
      updatedAt: rawUpdated != null ? DateTime.tryParse(rawUpdated) : null,
    );
  }

  factory PurchaseReference.decode(String raw) =>
      PurchaseReference.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}

class PurchaseJournal {
  PurchaseJournal(this.storage, this.account);
  final SecureStorageService storage;
  final int account;

  String get _legacyKey =>
      'purchase.v3.${Uri.encodeComponent(AppConfig.apiBaseUrl)}.$account';
  String get _key =>
      'purchase.v4.${Uri.encodeComponent(AppConfig.apiBaseUrl)}.$account';

  Future<List<PurchaseReference>> listAll() async {
    final entries = <PurchaseReference>[];
    final rawV4 = await storage.readReference(_key);
    if (rawV4 != null) {
      final decoded = jsonDecode(rawV4);
      if (decoded is! List) throw const FormatException();
      for (final item in decoded) {
        entries.add(PurchaseReference.fromJson(item as Map<String, dynamic>));
      }
    }

    // Migración segura desde purchase.v3 sin perder operaciones pendientes.
    final rawV3 = await storage.readReference(_legacyKey);
    if (rawV3 != null && rawV3.trim().isNotEmpty) {
      try {
        final legacy = PurchaseReference.decode(rawV3);
        final exists = entries.any((e) => _sameAttempt(e, legacy));
        if (!exists) {
          entries.add(legacy);
        }
        await _persist(entries);
        await storage.writeReference(_legacyKey, null);
      } catch (_) {
        // Conserva el registro legado si no pudo migrarse limpiamente.
      }
    }

    entries.sort((a, b) {
      final at = a.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bt = b.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bt.compareTo(at);
    });
    return entries;
  }

  Future<PurchaseReference?> read({
    String? attemptId,
    int? orderId,
    int? quoteId,
    int? paymentId,
  }) async {
    final entries = await listAll();
    if (entries.isEmpty) return null;
    if (attemptId != null && attemptId.isNotEmpty) {
      for (final e in entries) {
        if (e.key == attemptId) return e;
      }
      return null;
    }
    if (orderId != null) {
      for (final e in entries) {
        if (e.order == orderId) return e;
      }
      return null;
    }
    if (paymentId != null) {
      for (final e in entries) {
        if (e.payment == paymentId) return e;
      }
      return null;
    }
    if (quoteId != null && quoteId > 0) {
      for (final e in entries) {
        if (e.quote == quoteId) return e;
      }
      return null;
    }
    return entries.first;
  }

  Future<void> save(PurchaseReference value) async {
    final entries = await listAll();
    final stamped = value.updatedAt == null ? value.withIds() : value;
    final idx = entries.indexWhere((e) => _sameAttempt(e, stamped));
    if (idx >= 0) {
      entries[idx] = stamped;
    } else {
      entries.insert(0, stamped);
    }
    await _persist(entries);
  }

  Future<void> remove({
    String? attemptId,
    int? orderId,
    int? quoteId,
  }) async {
    final entries = await listAll();
    entries.removeWhere((e) {
      if (attemptId != null && attemptId.isNotEmpty) return e.key == attemptId;
      if (orderId != null) return e.order == orderId;
      if (quoteId != null && quoteId > 0) return e.quote == quoteId;
      return false;
    });
    await _persist(entries);
  }

  Future<void> clear({String? attemptId, int? orderId}) async {
    if (attemptId != null || orderId != null) {
      await remove(attemptId: attemptId, orderId: orderId);
      return;
    }
    await storage.writeReference(_key, null);
    await storage.writeReference(_legacyKey, null);
  }

  bool _sameAttempt(PurchaseReference a, PurchaseReference b) {
    if (a.key == b.key) return true;
    if (a.order != null && b.order != null && a.order == b.order) return true;
    if (a.payment != null && b.payment != null && a.payment == b.payment) {
      return true;
    }
    if (a.quote > 0 && b.quote > 0 && a.quote == b.quote) return true;
    return false;
  }

  Future<void> _persist(List<PurchaseReference> entries) async {
    if (entries.isEmpty) {
      await storage.writeReference(_key, null);
      return;
    }
    final encoded = jsonEncode(entries.map((e) => e.toJson()).toList());
    await storage.writeReference(_key, encoded);
    if (await storage.readReference(_key) != encoded) {
      throw StateError('No se pudo guardar la compra');
    }
  }
}
