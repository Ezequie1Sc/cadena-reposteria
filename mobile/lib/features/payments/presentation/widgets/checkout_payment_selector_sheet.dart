import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../screens/add_card_screen.dart';

import '../../../../shared/widgets/feedback/staging_environment_banner.dart';
import '../../domain/entities/saved_card.dart';

import '../providers/saved_cards_provider.dart';
import 'animated_card_preview.dart';
import 'payment_button.dart';

enum CheckoutCardMode {
  savedCard,
  newCard,
  checkoutPro,
  alternative,
}

class CheckoutPaymentSelection {
  const CheckoutPaymentSelection({
    required this.paymentMethod,
    required this.mode,
    this.savedCard,
  });

  final String paymentMethod;
  final CheckoutCardMode mode;
  final SavedCard? savedCard;

  String get displayLabel {
    return switch (mode) {
      CheckoutCardMode.savedCard when savedCard != null =>
        '${savedCard!.brand.label} •••• ${savedCard!.lastFour}',
      CheckoutCardMode.newCard => 'Pagar con una tarjeta nueva',
      CheckoutCardMode.checkoutPro => 'Mercado Pago — Checkout Pro',
      _ => switch (paymentMethod) {
          'SPEI' => 'Transferencia SPEI',
          'CONTRA_ENTREGA' => 'Pago contra entrega',
          _ => 'Seleccionar método de pago',
        },
    };
  }
}

/// Selector de métodos de pago integrado directamente en CheckoutScreen con
/// cartera digital ("Tus tarjetas"), captura segura directa, Checkout Pro y
/// respeto estricto a las capacidades independientes de `GET /movil/pagos/capacidades`.
class CheckoutPaymentSelectorSheet extends ConsumerStatefulWidget {
  const CheckoutPaymentSelectorSheet({
    super.key,
    required this.availableOffers,
    required this.initialSelection,
    this.onChanged,
    this.embedded = false,
  });

  final Set<String> availableOffers;
  final CheckoutPaymentSelection initialSelection;

  /// Modo integrado en el paso «Pago»: notifica cada selección válida y no
  /// muestra el botón de confirmación propio.
  final ValueChanged<CheckoutPaymentSelection?>? onChanged;
  final bool embedded;

  @override
  ConsumerState<CheckoutPaymentSelectorSheet> createState() =>
      _CheckoutPaymentSelectorSheetState();
}

class _CheckoutPaymentSelectorSheetState
    extends ConsumerState<CheckoutPaymentSelectorSheet> {
  late String _paymentMethod;
  late CheckoutCardMode _mode;
  SavedCard? _selectedCard;
  bool _enrolling = false;
  String? _banner;

  @override
  void initState() {
    super.initState();
    _paymentMethod = widget.initialSelection.paymentMethod;
    _mode = widget.initialSelection.mode;
    _selectedCard = widget.initialSelection.savedCard;
    if (AppConfig.offersSavedCards) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(savedCardsProvider.notifier).refresh();
      });
    }
  }

  Future<void> _enrollCardFromCheckout(NativePaymentCapabilities caps) async {
    if (!caps.canEnrollSavedCards || _enrolling) return;
    setState(() {
      _enrolling = true;
      _banner = null;
    });
    try {
      final saved = await Navigator.of(context).push<SavedCard>(
        MaterialPageRoute(builder: (_) => const AddCardScreen()),
      );
      if (!mounted || saved == null || !caps.canPayWithNativeCard) return;
      setState(() {
        _paymentMethod = 'MERCADO_PAGO';
        _mode = CheckoutCardMode.savedCard;
        _selectedCard = saved;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _banner = 'No pudimos registrar la tarjeta. Intenta de nuevo.';
        });
      }
    } finally {
      if (mounted) setState(() => _enrolling = false);
    }
  }

  CheckoutPaymentSelection? _lastNotified;
  bool _notifiedOnce = false;

  void _notify(bool canConfirm) {
    final callback = widget.onChanged;
    if (callback == null) return;
    final next = canConfirm
        ? CheckoutPaymentSelection(
            paymentMethod: _paymentMethod,
            mode: _mode,
            savedCard: _selectedCard,
          )
        : null;
    final same = _notifiedOnce &&
        next?.paymentMethod == _lastNotified?.paymentMethod &&
        next?.mode == _lastNotified?.mode &&
        next?.savedCard?.id == _lastNotified?.savedCard?.id &&
        (next == null) == (_lastNotified == null);
    if (same) return;
    _notifiedOnce = true;
    _lastNotified = next;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) callback(next);
    });
  }

  @override
  Widget build(BuildContext context) {
    final wallet = ref.watch(savedCardsProvider);
    final caps = wallet.capabilities;
    final cs = Theme.of(context).colorScheme;
    final canConfirm = !_enrolling &&
        widget.availableOffers.contains(_paymentMethod) &&
        (_paymentMethod != 'MERCADO_PAGO' ||
            (!wallet.loading &&
                switch (_mode) {
                  CheckoutCardMode.newCard => caps.canPayWithNativeCard,
                  CheckoutCardMode.savedCard => caps.canPayWithNativeCard &&
                      wallet.cards.any(
                        (c) => c.id == _selectedCard?.id && c.isUsable,
                      ),
                  CheckoutCardMode.checkoutPro => caps.checkoutProAvailable,
                  _ => false,
                }));
    final hasMpOffer = widget.availableOffers.contains('MERCADO_PAGO');
    final otherOffers =
        widget.availableOffers.where((k) => k != 'MERCADO_PAGO').toList();
    final hasAlternatives =
        (hasMpOffer && caps.checkoutProAvailable) || otherOffers.isNotEmpty;
    _notify(canConfirm);

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const StagingEnvironmentBanner(
            isFinancialFlow: true,
            compact: true,
          ),
          const SizedBox(height: 8),
          if (AppConfig.offersSavedCards &&
              (!caps.canPayWithNativeCard || caps.canEnrollSavedCards)) ...[
            Text(
              'Tus tarjetas',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontFamily: 'Baloo 2',
                    fontWeight: FontWeight.w700,
                    color: cs.primary,
                  ),
            ),
            const SizedBox(height: 10),
            if (wallet.loading && wallet.cards.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: LinearProgressIndicator(minHeight: 4),
              )
            else if (wallet.cards.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.7),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      LucideIcons.walletCards,
                      size: 32,
                      color: cs.primary.withValues(alpha: 0.8),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Aún no tienes tarjetas guardadas',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      caps.canEnrollSavedCards
                          ? 'Guarda una tarjeta para pagar más rápido sin salir del checkout.'
                          : 'El registro de tarjetas está temporalmente no disponible.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: caps.canEnrollSavedCards && !_enrolling
                          ? () => _enrollCardFromCheckout(caps)
                          : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF6D0D1A),
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(LucideIcons.plus, size: 18),
                      label: const Text('Agregar nueva tarjeta'),
                    ),
                    if (!caps.canEnrollSavedCards) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Temporalmente no disponible',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ],
                ),
              )
            else ...[
              for (final card in wallet.cards) ...[
                _SheetOptionTile(
                  leading: CardBrandBadge(brand: card.brand, compact: true),
                  title: '${card.brand.label} •••• ${card.lastFour}',
                  subtitle: [
                    'Vence ${card.formattedExpiry}',
                    if (card.isDefault) 'Predeterminada',
                    if (card.isExpired) 'Vencida',
                    if (!caps.canPayWithNativeCard)
                      'Temporalmente no disponible',
                  ].join(' · '),
                  selected: _mode == CheckoutCardMode.savedCard &&
                      _selectedCard?.id == card.id,
                  enabled:
                      hasMpOffer && caps.canPayWithNativeCard && card.isUsable,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _paymentMethod = 'MERCADO_PAGO';
                      _mode = CheckoutCardMode.savedCard;
                      _selectedCard = card;
                    });
                  },
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 4),
              OutlinedButton(
                onPressed: caps.canEnrollSavedCards && !_enrolling
                    ? () => _enrollCardFromCheckout(caps)
                    : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: cs.primary,
                  side: BorderSide(
                    color: caps.canEnrollSavedCards
                        ? cs.primary
                        : cs.outlineVariant,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.plus, size: 18),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Agregar nueva tarjeta',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                    if (!caps.canEnrollSavedCards) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Temporalmente no disponible',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
          const SizedBox(height: 10),
          if (hasMpOffer && caps.canPayWithNativeCard)
            _SheetOptionTile(
              leading: Icon(
                LucideIcons.creditCard,
                color: cs.primary,
                size: 20,
              ),
              title: 'Pagar con una tarjeta nueva',
              subtitle: caps.canPayWithNativeCard
                  ? 'Sin guardar tu tarjeta · Captura segura Mercado Pago'
                  : 'Temporalmente no disponible',
              selected: _mode == CheckoutCardMode.newCard,
              enabled: hasMpOffer && caps.canPayWithNativeCard,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _paymentMethod = 'MERCADO_PAGO';
                  _mode = CheckoutCardMode.newCard;
                  _selectedCard = null;
                });
              },
            ),
          if (hasAlternatives) ...[
            const SizedBox(height: 18),
            Text(
              'Métodos alternativos',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontFamily: 'Baloo 2',
                    fontWeight: FontWeight.w700,
                    color: cs.primary,
                  ),
            ),
            const SizedBox(height: 10),
          ],
          if (hasMpOffer && caps.checkoutProAvailable) ...[
            _SheetOptionTile(
              leading: const Icon(
                LucideIcons.externalLink,
                color: Color(0xFF009EE3),
                size: 20,
              ),
              title: 'Mercado Pago — Checkout Pro',
              subtitle: 'Paga en la ventana oficial de Mercado Pago',
              selected: _mode == CheckoutCardMode.checkoutPro,
              enabled: true,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _paymentMethod = 'MERCADO_PAGO';
                  _mode = CheckoutCardMode.checkoutPro;
                  _selectedCard = null;
                });
              },
            ),
            const SizedBox(height: 8),
          ],
          for (final key in otherOffers) ...[
            _SheetOptionTile(
              leading: Icon(
                key == 'SPEI' ? LucideIcons.landmark : LucideIcons.banknote,
                color: cs.primary,
                size: 20,
              ),
              title:
                  key == 'SPEI' ? 'Transferencia SPEI' : 'Pago contra entrega',
              subtitle: key == 'SPEI'
                  ? 'Recibe los datos bancarios al confirmar'
                  : 'Liquida al recibir tu pedido',
              selected: _mode == CheckoutCardMode.alternative &&
                  _paymentMethod == key,
              enabled: true,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _paymentMethod = key;
                  _mode = CheckoutCardMode.alternative;
                  _selectedCard = null;
                });
              },
            ),
            const SizedBox(height: 8),
          ],
          if (wallet.error != null) ...[
            Text(wallet.error!, style: TextStyle(color: cs.error)),
            TextButton(
              onPressed: wallet.loading
                  ? null
                  : () => ref.read(savedCardsProvider.notifier).refresh(),
              child: const Text('Actualizar métodos'),
            ),
          ],
          if (_banner != null) ...[
            const SizedBox(height: 6),
            Text(
              _banner!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: cs.error,
                  ),
            ),
          ],
          if (!widget.embedded) ...[
            const SizedBox(height: 14),
            PaymentButton(
              label: 'Confirmar método',
              state: canConfirm
                  ? PaymentButtonState.idle
                  : PaymentButtonState.disabled,
              onPressed: () {
                Navigator.of(context).pop(
                  CheckoutPaymentSelection(
                    paymentMethod: _paymentMethod,
                    mode: _mode,
                    savedCard: _selectedCard,
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _SheetOptionTile extends StatelessWidget {
  const _SheetOptionTile({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final Widget leading;
  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Opacity(
      opacity: enabled ? 1.0 : 0.55,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? cs.primary.withValues(alpha: 0.06) : cs.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? cs.primary
                  : cs.outlineVariant.withValues(alpha: 0.75),
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              SizedBox(width: 44, child: Center(child: leading)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected
                      ? cs.primary
                      : cs.onSurfaceVariant.withValues(alpha: 0.3),
                ),
                child: selected
                    ? const Icon(Icons.check, size: 14, color: Colors.white)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
