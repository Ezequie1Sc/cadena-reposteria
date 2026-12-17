import '../../../../shared/widgets/feedback/staging_environment_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/router/app_routes.dart';
import '../../domain/entities/saved_card.dart';
import '../providers/saved_cards_provider.dart';
import '../widgets/animated_card_preview.dart';
import '../widgets/saved_card_carousel.dart';

/// Cartera digital "Mis tarjetas" accesible desde el perfil del cliente.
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

  @override
  Widget build(BuildContext context) {
    final wallet = ref.watch(savedCardsProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mis tarjetas'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(savedCardsProvider.notifier).refresh(),
          child: wallet.loading && wallet.cards.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : wallet.cards.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        const StagingEnvironmentBanner(isFinancialFlow: true),
                        const SizedBox(height: 48),
                        Icon(
                          LucideIcons.walletCards,
                          size: 54,
                          color: cs.primary.withValues(alpha: 0.75),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Aún no tienes tarjetas guardadas',
                          textAlign: TextAlign.center,
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontFamily: 'Baloo 2',
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          wallet.error ??
                              'Agrega una tarjeta de forma segura para agilizar tus próximas compras en DulceGestión.',
                          textAlign: TextAlign.center,
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                        ),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          onPressed: wallet.capabilities.canEnrollSavedCards
                              ? () => context.push(AppRoutes.addCard)
                              : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF6D0D1A),
                            minimumSize: const Size.fromHeight(50),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(LucideIcons.plus),
                          label: const Text('Agregar tarjeta'),
                        ),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                      children: [
                        const StagingEnvironmentBanner(isFinancialFlow: true),
                        if (wallet.error != null) Text(wallet.error!),
                        SavedCardCarousel(
                          cards: wallet.cards,
                          selectedCardId: wallet.selectedCardId,
                          onCardSelected: (card) => ref
                              .read(savedCardsProvider.notifier)
                              .selectCard(card.id),
                        ),
                        const SizedBox(height: 24),
                        for (final card in wallet.cards) ...[
                          Card(
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: cs.outlineVariant.withValues(alpha: 0.7),
                              ),
                            ),
                            child: ListTile(
                              leading: CardBrandBadge(
                                brand: card.brand,
                                compact: true,
                              ),
                              title: Text(
                                '${card.brand.label} •••• ${card.lastFour}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                [
                                  'Vence ${card.formattedExpiry}',
                                  if (card.isDefault) 'Predeterminada',
                                  if (card.isExpired) 'Vencida',
                                ].join(' · '),
                                style: TextStyle(
                                  color: card.isExpired
                                      ? cs.error
                                      : cs.onSurfaceVariant,
                                ),
                              ),
                              trailing: PopupMenuButton<String>(
                                onSelected: (action) {
                                  if (action == 'default') {
                                    ref
                                        .read(savedCardsProvider.notifier)
                                        .setDefault(card.id);
                                  } else if (action == 'delete') {
                                    _confirmDelete(card);
                                  }
                                },
                                itemBuilder: (_) => [
                                  if (!card.isDefault && !card.isExpired)
                                    const PopupMenuItem(
                                      value: 'default',
                                      child: Text('Establecer predeterminada'),
                                    ),
                                  const PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Eliminar tarjeta'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: wallet.capabilities.canEnrollSavedCards
                              ? () => context.push(AppRoutes.addCard)
                              : null,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                            foregroundColor: cs.primary,
                            side: BorderSide(color: cs.primary),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(LucideIcons.plus),
                          label: const Text('Agregar tarjeta'),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }
}
