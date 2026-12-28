import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/router/app_routes.dart';
import '../../domain/entities/saved_card.dart';
import '../providers/saved_cards_provider.dart';
import '../widgets/animated_card_preview.dart';
import '../widgets/payment_button.dart';

/// Pantalla premium de selección de métodos de pago inspirada en la referencia
/// visual oficial de DulceGestión (tarjetas guardadas, agregar tarjeta y Checkout Pro).
class PaymentMethodsScreen extends ConsumerStatefulWidget {
  const PaymentMethodsScreen({
    super.key,
    this.amountLabel = '\$0.00 MXN',
    this.onConfirmSavedCard,
    this.onSelectCheckoutPro,
  });

  final String amountLabel;
  final ValueChanged<SavedCard>? onConfirmSavedCard;
  final VoidCallback? onSelectCheckoutPro;

  @override
  ConsumerState<PaymentMethodsScreen> createState() =>
      _PaymentMethodsScreenState();
}

class _PaymentMethodsScreenState extends ConsumerState<PaymentMethodsScreen> {
  bool _useCheckoutPro = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(savedCardsProvider.notifier).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final wallet = ref.watch(savedCardsProvider);
    final cs = Theme.of(context).colorScheme;
    final selected = wallet.selectedCard;
    final canPayWithSaved = !_useCheckoutPro &&
        wallet.capabilities.canPayWithNativeCard &&
        selected != null &&
        selected.isUsable;
    final canPay = _useCheckoutPro
        ? wallet.capabilities.checkoutProAvailable
        : canPayWithSaved;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Métodos de pago'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                children: [
                  Text(
                    'Métodos de pago',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontFamily: 'Baloo 2',
                          fontWeight: FontWeight.w700,
                          color: cs.primary,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Selecciona una tarjeta o método para continuar.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 20),
                  if (wallet.loading && wallet.cards.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else ...[
                    for (final card in wallet.cards) ...[
                      _SavedCardOptionTile(
                        card: card,
                        selected: !_useCheckoutPro &&
                            wallet.selectedCard?.id == card.id,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _useCheckoutPro = false);
                          ref
                              .read(savedCardsProvider.notifier)
                              .selectCard(card.id);
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                  if (AppConfig.offersSavedCards &&
                      wallet.capabilities.canEnrollSavedCards)
                    _ActionMethodTile(
                      icon: LucideIcons.circlePlus,
                      label: 'Agregar nueva tarjeta',
                      onTap: () => context.push(
                        AppRoutes.addCard,
                        extra: widget.amountLabel,
                      ),
                    ),
                  if (wallet.capabilities.checkoutProAvailable) ...[
                    const SizedBox(height: 12),
                    _CheckoutProOptionTile(
                      selected: _useCheckoutPro || wallet.cards.isEmpty,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _useCheckoutPro = true);
                      },
                    ),
                  ],
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                border: Border(
                  top: BorderSide(
                    color: cs.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Total a pagar',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                        ),
                      ),
                      Text(
                        widget.amountLabel,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: cs.primary,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  PaymentButton(
                    label: widget.onConfirmSavedCard == null &&
                            widget.onSelectCheckoutPro == null
                        ? 'Ir al checkout'
                        : 'Pagar ${widget.amountLabel}',
                    state: canPay ||
                            (wallet.cards.isEmpty &&
                                wallet.capabilities.checkoutProAvailable)
                        ? PaymentButtonState.idle
                        : PaymentButtonState.disabled,
                    onPressed: () {
                      if (widget.onConfirmSavedCard == null &&
                          widget.onSelectCheckoutPro == null) {
                        context.go(AppRoutes.checkout);
                        return;
                      }
                      if (_useCheckoutPro || wallet.cards.isEmpty) {
                        widget.onSelectCheckoutPro?.call();
                      } else if (selected != null) {
                        widget.onConfirmSavedCard?.call(selected);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        LucideIcons.shieldCheck,
                        size: 15,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Pago protegido por Mercado Pago',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedCardOptionTile extends StatelessWidget {
  const _SavedCardOptionTile({
    required this.card,
    required this.selected,
    required this.onTap,
  });

  final SavedCard card;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final subtitleParts = <String>[
      'Vence ${card.formattedExpiry}',
      if (card.isDefault) 'Predeterminada',
      if (card.isExpired) 'Vencida',
    ];

    return Semantics(
      selected: selected,
      button: true,
      label: '${card.brand.label} terminación ${card.lastFour}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: selected ? cs.primary.withValues(alpha: 0.05) : cs.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? cs.primary
                  : cs.outlineVariant.withValues(alpha: 0.8),
              width: selected ? 1.6 : 1.0,
            ),
          ),
          child: Row(
            children: [
              CardBrandBadge(brand: card.brand),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${card.brand.label} •••• ${card.lastFour}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                card.isExpired ? cs.error : cs.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected
                      ? cs.primary
                      : cs.onSurfaceVariant.withValues(alpha: 0.35),
                ),
                child: selected
                    ? const Icon(
                        Icons.check,
                        size: 15,
                        color: Colors.white,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionMethodTile extends StatelessWidget {
  const _ActionMethodTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.8)),
        ),
        child: Row(
          children: [
            Icon(icon, color: cs.primary, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: cs.primary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
            const Icon(
              LucideIcons.chevronRight,
              color: Color(0xFF6D0D1A),
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckoutProOptionTile extends StatelessWidget {
  const _CheckoutProOptionTile({
    required this.selected,
    required this.onTap,
  });

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? cs.primary.withValues(alpha: 0.05) : cs.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? cs.primary
                : cs.outlineVariant.withValues(alpha: 0.8),
            width: selected ? 1.6 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 34,
              decoration: BoxDecoration(
                color: const Color(0xFF009EE3).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                LucideIcons.externalLink,
                color: Color(0xFF009EE3),
                size: 18,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Mercado Pago Checkout Pro',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Alternativa oficial en navegador seguro',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected
                    ? cs.primary
                    : cs.onSurfaceVariant.withValues(alpha: 0.35),
              ),
              child: selected
                  ? const Icon(Icons.check, size: 15, color: Colors.white)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
