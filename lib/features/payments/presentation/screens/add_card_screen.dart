import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/widgets/feedback/staging_environment_banner.dart';
import '../../domain/entities/saved_card.dart';
import '../../data/financial_coordinator.dart';
import '../providers/saved_cards_provider.dart';
import '../widgets/animated_card_preview.dart';

class AddCardScreen extends ConsumerStatefulWidget {
  const AddCardScreen({super.key, this.amountLabel});
  final String? amountLabel;
  @override
  ConsumerState<AddCardScreen> createState() => _AddCardScreenState();
}

class _AddCardScreenState extends ConsumerState<AddCardScreen> {
  bool consent = false, busy = false;
  String? message;
  Future<void> submit() async {
    if (!consent || busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final coordinator = ref.read(financialCoordinatorProvider);
      final card = await coordinator.enroll(consent: consent);
      if (!mounted || !coordinator.current()) return;
      await ref.read(savedCardsProvider.notifier).refresh();
      if (!mounted || !coordinator.current()) return;
      if (card != null) {
        ref.read(savedCardsProvider.notifier).selectCard(card.id);
        Navigator.of(context).pop(card);
      } else {
        message = 'Captura cancelada o tarjeta no disponible.';
      }
    } catch (_) {
      message =
          'No pudimos confirmar el alta. Consulta tu cartera antes de continuar.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Agregar tarjeta')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const StagingEnvironmentBanner(isFinancialFlow: true),
                const SizedBox(height: 12),
                const AnimatedCardPreview(metadata: CardPreviewMetadata()),
                const SizedBox(height: 20),
                Text(
                  'Visa · Mastercard',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Text(
                  'Mercado Pago solicitará los datos en una pantalla protegida. Guardar la tarjeta no autoriza un cobro.',
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: consent,
                  onChanged:
                      busy ? null : (v) => setState(() => consent = v == true),
                  title: const Text('Guardar tarjeta para futuras compras'),
                ),
                const Text('Pago seguro mediante Mercado Pago'),
                if (message != null)
                  Semantics(liveRegion: true, child: Text(message!)),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: consent && !busy ? submit : null,
                  child: Text(
                    busy ? 'Verificando…' : 'Continuar con Mercado Pago',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
