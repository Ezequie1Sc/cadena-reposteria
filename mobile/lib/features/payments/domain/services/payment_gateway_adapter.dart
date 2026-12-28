import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../shared/providers/core_providers.dart';
import '../../data/repositories/native_payment_repository.dart';
import '../entities/saved_card.dart';
import '../entities/three_ds_challenge.dart';

/// El formulario seguro de tarjeta no pudo abrirse (por ejemplo, el SDK no
/// aceptó la configuración). No es una cancelación del usuario y no se envió
/// ningún pago: la captura ocurre antes de registrar cualquier intento.
class CardCaptureUnavailableException implements Exception {
  const CardCaptureUnavailableException();
}

/// Puente nativo Android (`dulcegestion/native_payment`) para FLAG_SECURE y
/// capacidades del SDK. Nunca transporta PAN ni CVV por canales personalizados.
class NativePaymentBridge {
  const NativePaymentBridge({
    MethodChannel channel = const MethodChannel('dulcegestion/native_payment'),
  }) : _channel = channel;

  final MethodChannel _channel;

  Future<void> setSecureScreen(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>('setSecureScreen', enabled);
    } catch (_) {
      // No bloquea en plataformas donde FLAG_SECURE no aplica (tests / web).
    }
  }

  Future<Map<String, dynamic>> getNativeCapabilities() async {
    try {
      final result =
          await _channel.invokeMapMethod<String, dynamic>('getCapabilities');
      return result ?? const <String, dynamic>{};
    } catch (_) {
      return const <String, dynamic>{
        'sdkAvailable': false,
        'secureScreenSupported': false,
        'threeDsSupported': false,
      };
    }
  }

  /// Lanza `MercadoPagoCardCaptureActivity` (Jetpack Compose + `PCIFieldState`)
  /// y devuelve únicamente el `token` efímero y metadatos seguros (nunca PAN/CVV).
  Future<Map<String, String>?> launchSecureCardCapture({
    required String publicKey,
    required String mode,
    String amountLabel = '',
    String sdkCardId = '',
    String lastFour = '',
    bool offerSave = false,
  }) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'launchSecureCardCapture',
        {
          'publicKey': publicKey,
          'mode': mode,
          'amountLabel': amountLabel,
          'sdkCardId': sdkCardId,
          'lastFour': lastFour,
          if (offerSave) 'offerSave': true,
        },
      );
      if (raw == null) return null;
      final token = (raw['token'] as String?)?.trim() ?? '';
      if (token.isEmpty) return null;
      return {
        'token': token,
        'brand': (raw['brand'] as String?)?.trim() ?? '',
        'type': raw['type'] as String? ?? '',
        'mode': (raw['mode'] as String?)?.trim() ?? '',
        if (((raw['saveToken'] as String?)?.trim() ?? '').isNotEmpty)
          'saveToken': (raw['saveToken'] as String).trim(),
      };
    } on PlatformException catch (e) {
      if (e.code == 'capture_unavailable') {
        throw const CardCaptureUnavailableException();
      }
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Presenta el desafío 3DS en `ThreeDsChallengeActivity` (WebView aislada).
  ///
  /// Solo viajan el HTML verificado, sus encabezados de protección y el
  /// vencimiento. Nunca el Bearer, cookies ni identificadores de sesión.
  /// Cualquier resultado conduce únicamente a una consulta.
  Future<ThreeDsViewOutcome> presentThreeDsChallenge(
    ThreeDsChallengePage page,
  ) async {
    try {
      final raw = await _channel.invokeMethod<String>(
        'presentThreeDsChallenge',
        {
          'html': page.html,
          'headers': page.protectionHeaders,
          'expiresAtEpochMs': page.expiresAt.millisecondsSinceEpoch,
        },
      );
      return ThreeDsViewOutcome.fromWire(raw);
    } on PlatformException catch (e) {
      return e.code == 'unsupported'
          ? ThreeDsViewOutcome.unsupported
          : ThreeDsViewOutcome.failed;
    } on MissingPluginException {
      return ThreeDsViewOutcome.unsupported;
    }
  }
}

/// Contrato oficial para pagos nativos con tarjeta y cartera digital
/// alineado con FastAPI V3.6.0.
abstract interface class PaymentGatewayAdapter {
  Future<NativePaymentCapabilities> getCapabilities();

  Future<List<SavedCard>> listSavedCards();

  Future<SavedCard> saveTokenizedCard({
    required String cardToken,
    required String idempotencyKey,
    required String financialContext,
    bool setAsDefault = false,
  });

  Future<void> deleteSavedCard(String cardId);

  Future<void> setDefaultCard(String cardId);

  Future<NativePaymentResponse> payWithCard({
    required int orderId,
    required String cardToken,
    required String brandWireId,
    required CardPaymentType type,
    required String idempotencyKey,
    required String financialContext,
    String? savedCardId,
  });

  Future<NativePaymentResponse> checkPaymentStatus({
    required int orderId,
    required int paymentId,
  });

  Future<NativePaymentRecoveryResponse> recoverNativePayment({
    required int orderId,
    required String idempotencyKey,
  });

  Future<CardEnrollmentRecoveryResponse> recoverCardEnrollment({
    required String idempotencyKey,
  });

  Future<FinancialContextResponse> getFinancialContext();

  Future<FinancialResolutionResponse> resolveNativePayment({
    required int orderId,
    required String idempotencyKey,
    required String financialContext,
  });

  Future<FinancialResolutionResponse> resolveCardEnrollment({
    required String idempotencyKey,
    required String financialContext,
  });

  /// `POST /movil/pedidos/{oid}/pagos-nativos/{pid}/3ds` sin cuerpo y con el
  /// UUID original. Nunca envía un resultado del cliente.
  Future<ThreeDsChallengeResult> requestThreeDsChallenge({
    required int orderId,
    required int paymentId,
    required String idempotencyKey,
  });
}

/// Adaptador seguro de respaldo para pruebas o entornos aislados sin backend.
class DisabledNativePaymentGatewayAdapter implements PaymentGatewayAdapter {
  const DisabledNativePaymentGatewayAdapter();

  Never _unavailable() => throw const AppException(
        type: AppErrorType.serviceUnavailable,
        code: 'native_payments_disabled',
        message:
            'Los pagos integrados con tarjeta no están habilitados por el servidor. Puedes continuar con Checkout Pro.',
      );

  @override
  Future<NativePaymentCapabilities> getCapabilities() async =>
      NativePaymentCapabilities.productionSafeDefault;

  @override
  Future<List<SavedCard>> listSavedCards() async => const <SavedCard>[];

  @override
  Future<SavedCard> saveTokenizedCard({
    required String cardToken,
    required String idempotencyKey,
    required String financialContext,
    bool setAsDefault = false,
  }) async =>
      _unavailable();

  @override
  Future<void> deleteSavedCard(String cardId) async => _unavailable();

  @override
  Future<void> setDefaultCard(String cardId) async => _unavailable();

  @override
  Future<NativePaymentResponse> payWithCard({
    required int orderId,
    required String cardToken,
    required String brandWireId,
    required CardPaymentType type,
    required String idempotencyKey,
    required String financialContext,
    String? savedCardId,
  }) async =>
      _unavailable();

  @override
  Future<NativePaymentResponse> checkPaymentStatus({
    required int orderId,
    required int paymentId,
  }) async =>
      _unavailable();

  @override
  Future<NativePaymentRecoveryResponse> recoverNativePayment({
    required int orderId,
    required String idempotencyKey,
  }) async =>
      _unavailable();

  @override
  Future<CardEnrollmentRecoveryResponse> recoverCardEnrollment({
    required String idempotencyKey,
  }) async =>
      _unavailable();

  @override
  Future<FinancialContextResponse> getFinancialContext() async =>
      _unavailable();

  @override
  Future<FinancialResolutionResponse> resolveNativePayment({
    required int orderId,
    required String idempotencyKey,
    required String financialContext,
  }) async =>
      _unavailable();

  @override
  Future<FinancialResolutionResponse> resolveCardEnrollment({
    required String idempotencyKey,
    required String financialContext,
  }) async =>
      _unavailable();

  @override
  Future<ThreeDsChallengeResult> requestThreeDsChallenge({
    required int orderId,
    required int paymentId,
    required String idempotencyKey,
  }) async =>
      const ThreeDsChallengeRejected(ThreeDsRejection.unavailable);
}

final nativePaymentBridgeProvider = Provider<NativePaymentBridge>(
  (_) => const NativePaymentBridge(),
);

/// Conecta dinámicamente con el contrato V3.6.0 (`GET /movil/pagos/capacidades`).
final paymentGatewayAdapterProvider = Provider<PaymentGatewayAdapter>(
  (ref) {
    final storage = ref.watch(secureStorageServiceProvider);
    return ApiPaymentGatewayAdapter(
      ref.watch(dioClientProvider).instance,
      generation: () => storage.generation,
    );
  },
);
