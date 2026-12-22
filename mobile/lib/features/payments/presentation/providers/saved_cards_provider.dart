import '../../data/financial_coordinator.dart';
import '../../../../core/config/app_config.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/saved_card.dart';
import '../../domain/services/payment_gateway_adapter.dart';

class SavedCardsState extends Equatable {
  const SavedCardsState({
    this.cards = const [],
    this.selectedCardId,
    this.loading = false,
    this.error,
    this.capabilities = NativePaymentCapabilities.unavailable,
  });

  final List<SavedCard> cards;
  final String? selectedCardId;
  final bool loading;
  final String? error;
  final NativePaymentCapabilities capabilities;

  SavedCard? get selectedCard {
    if (cards.isEmpty) return null;
    if (selectedCardId != null) {
      for (final card in cards) {
        if (card.id == selectedCardId) return card;
      }
    }
    for (final card in cards) {
      if (card.isDefault) return card;
    }
    return cards.first;
  }

  SavedCardsState copyWith({
    List<SavedCard>? cards,
    String? selectedCardId,
    bool? loading,
    String? error,
    bool clearError = false,
    NativePaymentCapabilities? capabilities,
  }) {
    return SavedCardsState(
      cards: cards ?? this.cards,
      selectedCardId: selectedCardId ?? this.selectedCardId,
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
      capabilities: capabilities ?? this.capabilities,
    );
  }

  @override
  List<Object?> get props => [
        cards,
        selectedCardId,
        loading,
        error,
        capabilities,
      ];
}

class SavedCardsNotifier extends Notifier<SavedCardsState> {
  @override
  SavedCardsState build() => const SavedCardsState();

  PaymentGatewayAdapter get _gateway => ref.read(paymentGatewayAdapterProvider);

  int _epoch = 0;
  void reset() {
    _epoch++;
    state = const SavedCardsState();
  }

  Future<void> refresh() async {
    final epoch = ++_epoch;
    state = state.copyWith(loading: true, clearError: true);
    try {
      var pending = false;
      if (AppConfig.supportsNativeCardFlow) {
        try {
          final coordinator = ref.read(financialCoordinatorProvider);
          await coordinator.restore();
          pending = (await coordinator.journal.listAll())
              .any((e) => e.orderId == null);
        } catch (_) {
          pending = true;
        }
      }
      if (epoch != _epoch) return;
      final remote = await _gateway.getCapabilities();
      final capabilities = AppConfig.isProduction
          ? NativePaymentCapabilities(
              nativePaymentsEnabled: false,
              savedCardsEnabled: false,
              checkoutProAvailable: remote.checkoutProAvailable,
            )
          : AppConfig.offersCheckoutPro
              ? remote
              : NativePaymentCapabilities(
                  nativePaymentsEnabled: remote.nativePaymentsEnabled,
                  savedCardsEnabled: remote.savedCardsEnabled,
                  checkoutProAvailable: false,
                  publicKey: remote.publicKey,
                  supportedBrands: remote.supportedBrands,
                  additionalAuthentication: remote.additionalAuthentication,
                );
      if (epoch != _epoch) return;
      final cards = capabilities.savedCardsEnabled
          ? await _gateway.listSavedCards()
          : const <SavedCard>[];
      if (epoch != _epoch) return;
      String? nextSelected = state.selectedCardId;
      if (nextSelected == null || !cards.any((c) => c.id == nextSelected)) {
        nextSelected = cards.isEmpty
            ? null
            : cards
                .firstWhere((c) => c.isDefault, orElse: () => cards.first)
                .id;
      }
      state = state.copyWith(
        cards: cards,
        selectedCardId: nextSelected,
        capabilities: capabilities,
        loading: false,
        clearError: !pending,
        error: pending ? 'Alta en conciliación. Desliza para consultar.' : null,
      );
    } catch (e) {
      if (epoch != _epoch) return;
      state = const SavedCardsState(
        loading: false,
        error: 'No pudimos cargar tus tarjetas guardadas.',
      );
    }
  }

  void selectCard(String cardId) {
    if (!state.cards.any((c) => c.id == cardId)) return;
    state = state.copyWith(selectedCardId: cardId);
  }

  Future<bool> setDefault(String cardId) async {
    final epoch = _epoch;
    try {
      if (!(await _gateway.getCapabilities()).savedCardsEnabled ||
          epoch != _epoch) {
        return false;
      }
      await _gateway.setDefaultCard(cardId);
      if (epoch != _epoch) return false;
      final updated = state.cards
          .map((c) => c.copyWith(isDefault: c.id == cardId))
          .toList();
      state = state.copyWith(cards: updated, selectedCardId: cardId);
      return true;
    } catch (_) {
      if (epoch != _epoch) return false;
      state = state.copyWith(
        error: 'No pudimos actualizar tu tarjeta predeterminada.',
      );
      return false;
    }
  }

  Future<bool> deleteCard(String cardId) async {
    final epoch = _epoch;
    try {
      if (!(await _gateway.getCapabilities()).savedCardsEnabled ||
          epoch != _epoch) {
        return false;
      }
      await _gateway.deleteSavedCard(cardId);
      if (epoch != _epoch) return false;
      final remaining = state.cards.where((c) => c.id != cardId).toList();
      final nextSelected = remaining.isEmpty
          ? null
          : remaining
              .firstWhere((c) => c.isDefault, orElse: () => remaining.first)
              .id;
      state = state.copyWith(
        cards: remaining,
        selectedCardId: nextSelected,
        clearError: true,
      );
      return true;
    } catch (_) {
      if (epoch != _epoch) return false;
      state = state.copyWith(
        error: 'No pudimos eliminar la tarjeta seleccionada.',
      );
      return false;
    }
  }
}

final savedCardsProvider =
    NotifierProvider<SavedCardsNotifier, SavedCardsState>(
  SavedCardsNotifier.new,
);
