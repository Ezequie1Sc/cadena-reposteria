import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/v5_design_system.dart';
import '../../../../shared/widgets/feedback/staging_environment_banner.dart';
import '../../../orders/presentation/widgets/orders_ui.dart';
import '../../domain/entities/saved_card.dart';
import '../providers/saved_cards_provider.dart';
import '../widgets/bank_card_face.dart';

/// Cartera digital «Mis tarjetas» (reutiliza la cartera Mercado Pago).
///
/// Las acciones se habilitan solo según `GET /movil/pagos/capacidades`.
class SavedCardsScreen extends ConsumerStatefulWidget {
  const SavedCardsScreen({super.key});

  @override
  ConsumerState<SavedCardsScreen> createState() => _SavedCardsScreenState();
}

class _SavedCardsScreenState extends ConsumerState<SavedCardsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(savedCardsProvider.notifier).refresh();
    });
  }

  Future<void> _confirmDelete(SavedCard card) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar tarjeta'),
        content: Text(
          '¿Deseas eliminar tu ${card.brand.label} terminación ${card.lastFour}? '
          'Ya no aparecerá en tus próximas compras y deberás registrarla nuevamente si deseas usarla.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref.read(savedCardsProvider.notifier).deleteCard(card.id);
    }
  }

  Future<void> _actions(SavedCard card) async {
    unawaited(HapticFeedback.selectionClick());
    ref.read(savedCardsProvider.notifier).selectCard(card.id);
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${card.brand.label} •••• ${card.lastFour}',
                style: V5Typography.body.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              if (!card.isDefault && card.isUsable)
                ListTile(
                  leading: const Icon(LucideIcons.circleCheck),
                  title: const Text('Establecer predeterminada'),
                  onTap: () => Navigator.pop(ctx, 'default'),
                ),
              ListTile(
                leading: const Icon(LucideIcons.trash2),
                title: const Text('Eliminar tarjeta'),
                onTap: () => Navigator.pop(ctx, 'delete'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'default') {
      await ref.read(savedCardsProvider.notifier).setDefault(card.id);
    } else if (action == 'delete') {
      await _confirmDelete(card);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallet = ref.watch(savedCardsProvider);
    final caps = wallet.capabilities;
    final accent = OrderColors.accent(context);
    final hasDefault = wallet.cards.any((c) => c.isDefault);

    final children = <Widget>[
      const StagingEnvironmentBanner(isFinancialFlow: true, compact: true),
      const SizedBox(height: V5Spacing.md),
    ];
    if (wallet.loading && wallet.cards.isEmpty) {
      children.addAll([
        for (var i = 0; i < 2; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: V5Spacing.lg),
            child: AspectRatio(
              aspectRatio: 1.75,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFEFE8E0),
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
      ]);
    } else if (wallet.cards.isEmpty) {
      children.addAll([
        const SizedBox(height: 32),
        Center(
          child: Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.withValues(alpha: 0.08),
            ),
            child: Icon(LucideIcons.walletCards, size: 32, color: accent),
          ),
        ),
        const SizedBox(height: V5Spacing.lg),
        Text(
          'Aún no tienes tarjetas guardadas',
          textAlign: TextAlign.center,
          style: V5Typography.body.copyWith(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: V5Colors.textPrimary(context),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          wallet.error ??
              (caps.canEnrollSavedCards
                  ? 'Agrega una tarjeta de forma segura para agilizar tus compras.'
                  : 'El registro de tarjetas no está disponible en este momento.'),
          textAlign: TextAlign.center,
          style: V5Typography.caption.copyWith(
            color: V5Colors.textSecondary(context),
          ),
        ),
      ]);
    } else {
      if (wallet.error != null) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: V5Spacing.md),
            child: Text(
              wallet.error!,
              style: V5Typography.caption.copyWith(color: OrderColors.warning),
            ),
          ),
        );
      }
      for (final (i, card) in wallet.cards.indexed) {
        final selected = wallet.selectedCardId == card.id;
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: V5Spacing.lg),
            child: Semantics(
              button: true,
              selected: selected,
              label:
                  '${card.brand.label} terminación ${card.lastFour}${card.isDefault ? ', predeterminada' : ''}',
              child: V5Pressable(
                child: GestureDetector(
                  onTap: () => _actions(card),
                  child: AnimatedScale(
                    scale: selected ? 1 : 0.98,
                    duration: V5Motion.resolve(context, V5Motion.fast),
                    curve: V5Motion.standard,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ExcludeSemantics(
                          child: BankCardFace(
                            card: card,
                            primary: card.isDefault || (!hasDefault && i == 0),
                            selected: selected,
                          ),
                        ),
                        if (card.isDefault ||
                            card.isExpired ||
                            card.isDeletionUncertain) ...[
                          const SizedBox(height: 8),
                          Text(
                            card.isDeletionUncertain
                                ? 'Eliminación en verificación'
                                : card.isExpired
                                    ? 'Tarjeta vencida'
                                    : 'Tarjeta predeterminada',
                            style: V5Typography.caption.copyWith(
                              color: card.isDefault && !card.isExpired
                                  ? accent
                                  : OrderColors.warning,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }
    }
    children.addAll([
      const SizedBox(height: V5Spacing.sm),
      Material(
        color: OrderColors.surface(context),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: caps.canEnrollSavedCards
              ? () => context.push(AppRoutes.addCard)
              : null,
          child: SizedBox(
            height: 54,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  LucideIcons.plus,
                  size: 18,
                  color: caps.canEnrollSavedCards
                      ? accent
                      : V5Colors.textMuted(context),
                ),
                const SizedBox(width: 8),
                Text(
                  'Agregar tarjeta',
                  style: V5Typography.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: caps.canEnrollSavedCards
                        ? accent
                        : V5Colors.textMuted(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: V5Spacing.lg),
      const Row(
        children: [
          Icon(LucideIcons.shieldCheck, size: 16, color: OrderColors.success),
          SizedBox(width: 6),
          Expanded(
            child: Text(
              'Tus datos financieros están protegidos.',
              style: TextStyle(fontSize: 13, color: OrderColors.success),
            ),
          ),
        ],
      ),
    ]);

    return Scaffold(
      backgroundColor: OrderColors.background(context),
      appBar: const OrdersTopBar(title: 'Mis tarjetas'),
      body: RefreshIndicator(
        color: V5Colors.burgundy,
        onRefresh: () => ref.read(savedCardsProvider.notifier).refresh(),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                V5Spacing.lg,
                V5Spacing.sm,
                V5Spacing.lg,
                V5Spacing.xxl + MediaQuery.paddingOf(context).bottom,
              ),
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}
