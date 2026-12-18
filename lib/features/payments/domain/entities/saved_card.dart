import 'package:equatable/equatable.dart';

/// Marcas de tarjeta oficialmente soportadas por Mercado Pago México.
enum CardBrand {
  visa('Visa', 'visa', 16, 3, false),
  mastercard('Mastercard', 'master', 16, 3, false),
  amex('American Express', 'amex', 15, 4, true),
  unknown('Tarjeta', 'unknown', 16, 3, false);

  const CardBrand(
    this.label,
    this.wireId,
    this.expectedDigits,
    this.cvvLength,
    this.cvvOnFront,
  );

  final String label;
  final String wireId;
  final int expectedDigits;
  final int cvvLength;
  final bool cvvOnFront;

  /// Detecta la marca únicamente a partir de prefijos BIN seguros (sin almacenar PAN).
  static CardBrand detectFromPrefix(String digitsOnly) {
    if (digitsOnly.isEmpty) return CardBrand.unknown;
    if (digitsOnly.startsWith('4')) return CardBrand.visa;
    if (digitsOnly.startsWith('34') || digitsOnly.startsWith('37')) {
      return CardBrand.amex;
    }
    if (digitsOnly.length >= 2) {
      final firstTwo = int.tryParse(digitsOnly.substring(0, 2)) ?? 0;
      if (firstTwo >= 51 && firstTwo <= 55) return CardBrand.mastercard;
    }
    if (digitsOnly.length >= 4) {
      final firstFour = int.tryParse(digitsOnly.substring(0, 4)) ?? 0;
      if (firstFour >= 2221 && firstFour <= 2720) return CardBrand.mastercard;
    }
    return CardBrand.unknown;
  }

  static CardBrand fromWire(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return switch (normalized) {
      'visa' || 'debvisa' => CardBrand.visa,
      'master' || 'mastercard' || 'debmaster' => CardBrand.mastercard,
      'amex' || 'american_express' || 'american express' => CardBrand.amex,
      _ => CardBrand.unknown,
    };
  }
}

/// Estado oficial de una tarjeta en `SavedCard.estado` (FastAPI V3.6.0).
enum SavedCardStatus {
  activa('ACTIVA'),
  eliminacionIncierta('ELIMINACION_INCIERTA');

  const SavedCardStatus(this.wireValue);
  final String wireValue;

  static SavedCardStatus fromWire(String? raw) {
    final normalized = (raw ?? '').trim().toUpperCase();
    if (normalized != 'ACTIVA') {
      return SavedCardStatus.eliminacionIncierta;
    }
    return SavedCardStatus.activa;
  }
}

/// Tipo oficial de tarjeta en `CardPayment.tipo` (FastAPI V3.6.0).
enum CardPaymentType {
  creditCard('credit_card'),
  debitCard('debit_card');

  const CardPaymentType(this.wireValue);
  final String wireValue;
}

/// Acciones oficiales de `NativePayment.accion` (FastAPI V3.6.0).
enum NativePaymentAction {
  consultar('CONSULTAR'),
  finalizar('FINALIZAR'),
  revision('REVISION');

  const NativePaymentAction(this.wireValue);
  final String wireValue;

  static NativePaymentAction? tryParse(String? raw) {
    final normalized = (raw ?? '').trim().toUpperCase();
    for (final v in NativePaymentAction.values) {
      if (v.wireValue == normalized) return v;
    }
    return null;
  }
}

/// Representación exacta del esquema `SavedCard` en FastAPI V3.6.0.
/// Nunca contiene PAN completo ni CVV.
class SavedCard extends Equatable {
  const SavedCard({
    required this.id,
    required this.brand,
    required this.lastFour,
    required this.expirationMonth,
    required this.expirationYear,
    this.sdkCardId = '',
    this.cardholderName = '',
    this.isDefault = false,
    this.status = SavedCardStatus.activa,
  });

  factory SavedCard.fromJson(Map<String, dynamic> json) {
    return SavedCard(
      id: (json['id'] as String? ?? '').trim(),
      sdkCardId: (json['tarjeta_sdk'] as String? ?? '').trim(),
      brand: const {'visa', 'master', 'amex'}.contains(json['marca'])
          ? CardBrand.fromWire(json['marca'] as String?)
          : CardBrand.unknown,
      lastFour: (json['ultimos_cuatro'] as String? ?? '').trim(),
      expirationMonth: (json['mes'] as num?)?.toInt() ?? 1,
      expirationYear: (json['anio'] as num?)?.toInt() ?? 2000,
      isDefault: json['predeterminada'] == true,
      status: SavedCardStatus.fromWire(json['estado'] as String?),
    );
  }

  /// Identificador interno UUID de DulceGestión (nunca sustituir por `sdkCardId`).
  final String id;

  /// Referencia externa de tarjeta para tokenización de CVV en el SDK (`tarjeta_sdk`).
  final String sdkCardId;
  final CardBrand brand;
  final String lastFour;
  final int expirationMonth;
  final int expirationYear;
  final String cardholderName;
  final bool isDefault;
  final SavedCardStatus status;

  bool get isDeletionUncertain => status == SavedCardStatus.eliminacionIncierta;

  String get formattedExpiry {
    final mm = expirationMonth.toString().padLeft(2, '0');
    final yy = (expirationYear % 100).toString().padLeft(2, '0');
    return '$mm/$yy';
  }

  bool isExpiredAt([DateTime? now]) {
    final ref = (now ?? DateTime.now()).toUtc();
    final fullYear =
        expirationYear < 100 ? 2000 + expirationYear : expirationYear;
    if (fullYear < ref.year) return true;
    if (fullYear == ref.year && expirationMonth < ref.month) return true;
    return false;
  }

  bool get isExpired => isExpiredAt();

  bool get isUsable =>
      expirationMonth >= 1 &&
      expirationMonth <= 12 &&
      !isExpired &&
      !isDeletionUncertain;

  SavedCard copyWith({
    bool? isDefault,
    SavedCardStatus? status,
  }) =>
      SavedCard(
        id: id,
        sdkCardId: sdkCardId,
        brand: brand,
        lastFour: lastFour,
        expirationMonth: expirationMonth,
        expirationYear: expirationYear,
        cardholderName: cardholderName,
        isDefault: isDefault ?? this.isDefault,
        status: status ?? this.status,
      );

  @override
  List<Object?> get props => [
        id,
        sdkCardId,
        brand,
        lastFour,
        expirationMonth,
        expirationYear,
        cardholderName,
        isDefault,
        status,
      ];
}

/// Respuesta exacta del esquema `NativePayment` en FastAPI V3.6.0.
class NativePaymentResponse extends Equatable {
  const NativePaymentResponse({
    required this.paymentId,
    required this.status,
    required this.orderStatus,
    required this.reservationStatus,
    required this.actionRaw,
    required this.currency,
    required this.amount,
    required this.canRetry,
    this.cardEnrollmentMode = 'OPERACION_INDEPENDIENTE',
  });

  factory NativePaymentResponse.fromJson(Map<String, dynamic> json) {
    return NativePaymentResponse(
      paymentId: json['operacion_incierta'] == true ||
              json['puede_reintentar'] is! bool
          ? 0
          : json['pago_id'] as int,
      status: (json['estado'] as String? ?? '').trim(),
      orderStatus: (json['estado_pedido'] as String? ?? '').trim(),
      reservationStatus: (json['estado_reserva'] as String? ?? '').trim(),
      actionRaw: (json['accion'] as String? ?? '').trim(),
      currency: (json['moneda'] as String? ?? '').trim(),
      amount: (json['importe'] as String? ?? '0.00').trim(),
      canRetry: json['puede_reintentar'] == true,
      cardEnrollmentMode:
          (json['registro_tarjeta'] as String? ?? 'OPERACION_INDEPENDIENTE')
              .trim(),
    );
  }

  final int paymentId;
  final String status;
  final String orderStatus;
  final String reservationStatus;
  final String actionRaw;
  final String currency;
  final String amount;
  final bool canRetry;
  final String cardEnrollmentMode;

  NativePaymentAction? get action => NativePaymentAction.tryParse(actionRaw);

  /// Solo es éxito comercial cuando el backend confirma FINALIZAR + pago aprobado
  /// y el pedido/reserva no están cancelados ni en revisión.
  bool get isCommerciallyConfirmed =>
      actionRaw == 'FINALIZAR' &&
      status == 'APROBADO' &&
      cardEnrollmentMode == 'OPERACION_INDEPENDIENTE' &&
      paymentId > 0 &&
      orderStatus == 'CONFIRMADO' &&
      reservationStatus == 'APLICADA' &&
      currency == 'MXN' &&
      !canRetry &&
      RegExp(r'^[0-9]+[.][0-9]{2}$').hasMatch(amount) &&
      (double.tryParse(amount) ?? 0) > 0;

  /// Pago recibido financieramente pero pedido aún en revisión.
  bool get isApprovedPendingReview =>
      status.toUpperCase() == 'APROBADO' && !isCommerciallyConfirmed;

  @override
  List<Object?> get props => [
        paymentId,
        status,
        orderStatus,
        reservationStatus,
        actionRaw,
        currency,
        amount,
        canRetry,
        cardEnrollmentMode,
      ];
}

/// Metadatos estrictamente enmascarados para alimentar `AnimatedCardPreview`.
/// Nunca almacena el PAN completo ni el CVV real.
class CardPreviewMetadata extends Equatable {
  const CardPreviewMetadata({
    this.brand = CardBrand.unknown,
    this.filledDigits = 0,
    this.lastFourVisible = '',
    this.cardholderName = '',
    this.expiryDisplay = 'MM/AA',
    this.cvvFilledDigits = 0,
    this.isCvvFocused = false,
  });

  final CardBrand brand;
  final int filledDigits;
  final String lastFourVisible;
  final String cardholderName;
  final String expiryDisplay;
  final int cvvFilledDigits;
  final bool isCvvFocused;

  String get maskedNumberDisplay {
    final total = brand.expectedDigits;
    final clamped = filledDigits.clamp(0, total);
    final chars = List<String>.filled(total, '•');
    if (lastFourVisible.isNotEmpty && clamped > 0) {
      final tail = lastFourVisible.length > 4
          ? lastFourVisible.substring(lastFourVisible.length - 4)
          : lastFourVisible;
      final start = (clamped - tail.length).clamp(0, total);
      for (var i = 0; i < tail.length && (start + i) < total; i++) {
        chars[start + i] = tail[i];
      }
    }
    if (brand == CardBrand.amex) {
      return '${chars.sublist(0, 4).join()} '
          '${chars.sublist(4, 10).join()} '
          '${chars.sublist(10, 15).join()}';
    }
    return '${chars.sublist(0, 4).join()} '
        '${chars.sublist(4, 8).join()} '
        '${chars.sublist(8, 12).join()} '
        '${chars.sublist(12, 16).join()}';
  }

  String get maskedCvvDisplay {
    final len = brand.cvvLength;
    final filled = cvvFilledDigits.clamp(0, len);
    return List<String>.generate(len, (i) => i < filled ? '•' : '○').join();
  }

  @override
  List<Object?> get props => [
        brand,
        filledDigits,
        lastFourVisible,
        cardholderName,
        expiryDisplay,
        cvvFilledDigits,
        isCvvFocused,
      ];
}

/// Etapas diferenciadas de procesamiento financiero nativo (sin porcentajes falsos).
enum NativePaymentStage {
  tokenizing('Protegiendo los datos de tu tarjeta'),
  preparingOrder('Preparando tu pedido'),
  processingFinancial('Procesando tu pago'),
  bankAuthentication('Esperando autenticación bancaria'),
  verifying('Verificando la confirmación'),
  reconciling('Conciliando tu compra');

  const NativePaymentStage(this.label);
  final String label;
}

/// Esquema exacto de `PaymentCapabilities` (`GET /movil/pagos/capacidades`) en V3.6.0.
class NativePaymentCapabilities extends Equatable {
  const NativePaymentCapabilities({
    required this.nativePaymentsEnabled,
    required this.savedCardsEnabled,
    required this.checkoutProAvailable,
    this.publicKey,
    this.supportedBrands = const [],
    this.additionalAuthentication = 'NO_DISPONIBLE',
  });

  factory NativePaymentCapabilities.fromJson(Map<String, dynamic> json) {
    final rawBrands = json['marcas'];
    if (json['checkout_pro'] is! bool ||
        json['pagos_nativos'] is! bool ||
        json['tarjetas_guardadas'] is! bool ||
        json['autenticacion_adicional'] is! String ||
        !json.containsKey('public_key') ||
        rawBrands is! List ||
        rawBrands.any((brand) => brand is! String)) {
      throw const FormatException('Capacidades incompletas');
    }
    final brands =
        rawBrands.cast<String>().where((brand) => brand.isNotEmpty).toList();
    final rawKey = (json['public_key'] as String?)?.trim();
    return NativePaymentCapabilities(
      checkoutProAvailable: json['checkout_pro'] == true,
      nativePaymentsEnabled: json['pagos_nativos'] == true,
      savedCardsEnabled: json['tarjetas_guardadas'] == true,
      supportedBrands: brands,
      additionalAuthentication:
          (json['autenticacion_adicional'] as String? ?? 'NO_DISPONIBLE')
              .trim(),
      publicKey: (rawKey == null || rawKey.isEmpty) ? null : rawKey,
    );
  }

  final bool nativePaymentsEnabled;
  final bool savedCardsEnabled;
  final bool checkoutProAvailable;
  final String? publicKey;
  final List<String> supportedBrands;
  final String additionalAuthentication;

  bool get isThreeDsAvailable =>
      additionalAuthentication.toUpperCase() != 'NO_DISPONIBLE';

  /// Valor reservado exacto del contrato V3.6.5 (`Literal["NO_DISPONIBLE", "3DS_2_0"]`).
  static const String threeDsWireValue = '3DS_2_0';

  /// Solo el literal exacto `3DS_2_0` habilita la presentación del desafío.
  bool get isThreeDsChallengeEnabled =>
      additionalAuthentication == threeDsWireValue;

  /// Un valor desconocido (fuera del contrato) bloquea el flujo nativo.
  bool get hasKnownAdditionalAuthentication =>
      additionalAuthentication == 'NO_DISPONIBLE' ||
      additionalAuthentication == threeDsWireValue;

  bool get _hasPublicKey => publicKey != null && publicKey!.isNotEmpty;

  /// Autorización específica para pagar con tarjeta nativa (`pagos_nativos` + `public_key`).
  bool get canPayWithNativeCard => nativePaymentsEnabled && _hasPublicKey;

  /// Autorización específica para registrar y administrar tarjetas (`tarjetas_guardadas` + `public_key`).
  bool get canEnrollSavedCards => savedCardsEnabled && _hasPublicKey;

  bool get canInitializeSdk => canPayWithNativeCard || canEnrollSavedCards;

  static const unavailable = NativePaymentCapabilities(
    nativePaymentsEnabled: false,
    savedCardsEnabled: false,
    checkoutProAvailable: false,
  );
  static const productionSafeDefault = NativePaymentCapabilities(
    nativePaymentsEnabled: false,
    savedCardsEnabled: false,
    checkoutProAvailable: true,
    additionalAuthentication: 'NO_DISPONIBLE',
  );

  @override
  List<Object?> get props => [
        nativePaymentsEnabled,
        savedCardsEnabled,
        checkoutProAvailable,
        publicKey,
        supportedBrands,
        additionalAuthentication,
      ];
}

/// Respuesta de `GET /movil/pedidos/{pedido_id}/pagos-nativos/recuperacion` (V3.6.2).
class NativePaymentRecoveryResponse extends Equatable {
  const NativePaymentRecoveryResponse({
    required this.attemptStatus,
    required this.isUncertainOperation,
    required this.actionRaw,
    required this.canRetry,
    this.paymentId,
    this.status = '',
    this.orderStatus = '',
    this.reservationStatus = '',
    this.currency = 'MXN',
    this.amount = '0.00',
    this.cardEnrollmentMode = 'OPERACION_INDEPENDIENTE',
  });

  factory NativePaymentRecoveryResponse.fromJson(Map<String, dynamic> json) {
    return NativePaymentRecoveryResponse(
      attemptStatus: (json['estado_intento'] as String? ?? '').trim(),
      isUncertainOperation: json['operacion_incierta'] != false ||
          json['puede_reintentar'] is! bool,
      paymentId: json['pago_id'] as int?,
      status: (json['estado'] as String? ?? '').trim(),
      orderStatus: (json['estado_pedido'] as String? ?? '').trim(),
      reservationStatus: (json['estado_reserva'] as String? ?? '').trim(),
      actionRaw: (json['accion'] as String? ?? '').trim(),
      currency: (json['moneda'] as String? ?? '').trim(),
      amount: (json['importe'] as String? ?? '0.00').trim(),
      canRetry: json['puede_reintentar'] == true,
      cardEnrollmentMode:
          (json['registro_tarjeta'] as String? ?? 'OPERACION_INDEPENDIENTE')
              .trim(),
    );
  }

  final String attemptStatus;
  final bool isUncertainOperation;
  final int? paymentId;
  final String status;
  final String orderStatus;
  final String reservationStatus;
  final String actionRaw;
  final String currency;
  final String amount;
  final bool canRetry;
  final String cardEnrollmentMode;

  NativePaymentAction? get action => NativePaymentAction.tryParse(actionRaw);

  /// `estado_intento = CHALLENGE_PENDIENTE`: la Order espera la autenticación
  /// bancaria 3DS. El backend responde `accion = REVISION` y
  /// `operacion_incierta = false`. Nunca habilita un segundo cobro.
  bool get isChallengePending =>
      attemptStatus == 'CHALLENGE_PENDIENTE' &&
      !isUncertainOperation &&
      actionRaw == 'REVISION' &&
      !canRetry &&
      (paymentId ?? 0) > 0 &&
      {'PENDIENTE', 'EN_PROCESO'}.contains(status);

  /// Estado final sin cargo: el servidor (V3.6.7 `native_status`) devuelve
  /// `accion = FINALIZAR` solo cuando el pago dejó `PENDIENTE`/`EN_PROCESO`,
  /// y `operacion_incierta = false`. Rechazado, cancelado o vencido no
  /// generan cobro. Sin reintento posible sobre ese pedido (reserva vencida,
  /// pedido no pagable), la operación está terminada.
  bool get isClosedWithoutCharge =>
      actionRaw == 'FINALIZAR' &&
      !isUncertainOperation &&
      !canRetry &&
      (paymentId ?? 0) > 0 &&
      currency == 'MXN' &&
      attemptStatus == status &&
      {'RECHAZADO', 'CANCELADO', 'VENCIDO'}.contains(status);

  bool get isCommerciallyConfirmed =>
      !isUncertainOperation &&
      attemptStatus == 'APROBADO' &&
      (paymentId ?? 0) > 0 &&
      actionRaw == 'FINALIZAR' &&
      status == 'APROBADO' &&
      cardEnrollmentMode == 'OPERACION_INDEPENDIENTE' &&
      orderStatus == 'CONFIRMADO' &&
      reservationStatus == 'APLICADA' &&
      currency == 'MXN' &&
      !canRetry &&
      RegExp(r'^[0-9]+[.][0-9]{2}$').hasMatch(amount) &&
      (double.tryParse(amount) ?? 0) > 0;

  @override
  List<Object?> get props => [
        attemptStatus,
        isUncertainOperation,
        paymentId,
        status,
        orderStatus,
        reservationStatus,
        actionRaw,
        currency,
        amount,
        canRetry,
        cardEnrollmentMode,
      ];
}

/// Respuesta de `GET /movil/cartera/tarjetas/recuperacion` (V3.6.2).
class CardEnrollmentRecoveryResponse extends Equatable {
  const CardEnrollmentRecoveryResponse({
    required this.actionRaw,
    required this.status,
    this.card,
  });

  factory CardEnrollmentRecoveryResponse.fromJson(Map<String, dynamic> json) {
    final rawCard = json['tarjeta'];
    return CardEnrollmentRecoveryResponse(
      actionRaw: (json['accion'] as String? ?? '').trim(),
      status: (json['estado'] as String? ?? '').trim(),
      card:
          rawCard is Map<String, dynamic> ? SavedCard.fromJson(rawCard) : null,
    );
  }

  final String actionRaw;
  final String status;
  final SavedCard? card;

  NativePaymentAction? get action => NativePaymentAction.tryParse(actionRaw);

  bool get isConfirmed =>
      action == NativePaymentAction.finalizar &&
      status.toUpperCase() == 'CONFIRMADA' &&
      card != null;

  /// `SIN_ENVIO_TARJETA`: verificación supervisada de que Cards no se inició.
  /// Finaliza la intención sin tarjeta. Nunca equivale a `CERRADA_SIN_ENVIO`.
  bool get isNotSent =>
      actionRaw == 'FINALIZAR' && status == 'SIN_ENVIO_TARJETA' && card == null;

  /// `ELIMINADA`: la intención termina sin tarjeta y no se reintenta sola.
  bool get isDeleted =>
      actionRaw == 'FINALIZAR' && status == 'ELIMINADA' && card == null;

  @override
  List<Object?> get props => [actionRaw, status, card];
}

/// Respuesta de `GET /movil/pagos/contexto` (FastAPI V3.6.3).
class FinancialContextResponse extends Equatable {
  const FinancialContextResponse({required this.contexto});

  factory FinancialContextResponse.fromJson(Map<String, dynamic> json) {
    return FinancialContextResponse(
      contexto: (json['contexto'] as String? ?? '').trim(),
    );
  }

  final String contexto;

  bool get isValid => RegExp(r'^[a-f0-9]{64}$').hasMatch(contexto);

  @override
  List<Object?> get props => [contexto];
}

/// Respuesta de `POST /movil/pedidos/{oid}/pagos-nativos/resolucion` y
/// `POST /movil/cartera/tarjetas/resolucion` (FastAPI V3.6.3 — REC-01).
class FinancialResolutionResponse extends Equatable {
  const FinancialResolutionResponse({
    required this.contexto,
    required this.clave,
    this.pedidoId,
    this.estado = 'CERRADA_SIN_ENVIO',
    this.accion = 'SOLICITAR_CONSENTIMIENTO',
    this.puedeReintentar = true,
    this.importe,
    this.moneda,
  });

  factory FinancialResolutionResponse.fromJson(Map<String, dynamic> json) {
    return FinancialResolutionResponse(
      contexto: json['contexto'] is String ? json['contexto'] as String : '',
      clave: json['clave'] is String ? json['clave'] as String : '',
      pedidoId: json['pedido_id'] is int ? json['pedido_id'] as int : null,
      // Sin valores por omisión: un campo ausente nunca se interpreta como cierre.
      estado: json['estado'] is String ? json['estado'] as String : '',
      accion: json['accion'] is String ? json['accion'] as String : '',
      puedeReintentar: json['puede_reintentar'] == true,
      importe: json['importe'] is String ? json['importe'] as String : null,
      moneda: json['moneda'] is String ? json['moneda'] as String : null,
    );
  }

  bool get _closedForConsent =>
      estado == 'CERRADA_SIN_ENVIO' &&
      accion == 'SOLICITAR_CONSENTIMIENTO' &&
      puedeReintentar;

  /// Coteja la resolución de pago con la intención persistida: clave, contexto,
  /// pedido idéntico, MXN y total decimal idéntico (contrato V3.6.3 REC-01).
  bool matchesPayment({
    required String idempotencyKey,
    required String financialContext,
    required int orderId,
    required String amount,
  }) =>
      _closedForConsent &&
      clave == idempotencyKey &&
      contexto == financialContext &&
      pedidoId == orderId &&
      moneda == 'MXN' &&
      importe == amount &&
      RegExp(r'^[0-9]+[.][0-9]{2}$').hasMatch(amount);

  /// Coteja la resolución de alta: clave y contexto idénticos y los tres
  /// campos comerciales nulos.
  bool matchesEnrollment({
    required String idempotencyKey,
    required String financialContext,
  }) =>
      _closedForConsent &&
      clave == idempotencyKey &&
      contexto == financialContext &&
      pedidoId == null &&
      importe == null &&
      moneda == null;

  final String contexto;
  final String clave;
  final int? pedidoId;
  final String estado;
  final String accion;
  final bool puedeReintentar;
  final String? importe;
  final String? moneda;

  bool get isClosedWithoutDispatch =>
      estado.toUpperCase() == 'CERRADA_SIN_ENVIO';

  bool get requiresExplicitConsent =>
      accion.toUpperCase() == 'SOLICITAR_CONSENTIMIENTO' && puedeReintentar;

  @override
  List<Object?> get props => [
        contexto,
        clave,
        pedidoId,
        estado,
        accion,
        puedeReintentar,
        importe,
        moneda,
      ];
}
