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

  /// Una intención anterior quedó sin respuesta (404): puede verificarse su
  /// cierre con REC-01 antes de un alta nueva.
  bool resolutionAvailable = false;
  String? message;

  Future<void> submit({bool replaceClosed = false}) async {
    if (!consent || busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final coordinator = ref.read(financialCoordinatorProvider);
      final result = await coordinator.enroll(
        consent: consent,
        replaceClosed: replaceClosed,
      );
      if (!mounted || !coordinator.current()) return;
      await ref.read(savedCardsProvider.notifier).refresh();
      if (!mounted || !coordinator.current()) return;
      resolutionAvailable = false;
      switch (result.outcome) {
        case EnrollmentOutcome.saved:
          final card = result.card!;
          ref.read(savedCardsProvider.notifier).selectCard(card.id);
          Navigator.of(context).pop(card);
          return;
        case EnrollmentOutcome.cancelled:
          message = 'Captura cancelada o tarjeta no disponible.';
        case EnrollmentOutcome.notSent:
          message =
              'Tu tarjeta anterior no llegó a registrarse y no se guardó. Puedes agregarla de nuevo cuando quieras.';
        case EnrollmentOutcome.deleted:
          message =
              'El registro anterior terminó sin guardar la tarjeta. Revisa tu cartera antes de continuar.';
        case EnrollmentOutcome.resolutionAvailable:
          resolutionAvailable = true;
          message =
              'Tenemos un registro anterior sin confirmar. Verifícalo antes de agregar otra tarjeta.';
        case EnrollmentOutcome.consentRequired:
          message = null;
      }
    } catch (_) {
      message =
          'No pudimos confirmar el alta. Consulta tu cartera antes de continuar.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// REC-01: verifica el cierre del registro anterior y, solo con
  /// consentimiento explícito, inicia una captura nueva con otro UUID.
  Future<void> verifyPrevious() async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    EnrollmentOutcome? outcome;
    try {
      final coordinator = ref.read(financialCoordinatorProvider);
      outcome = (await coordinator.resolveEnrollment()).outcome;
      if (!mounted || !coordinator.current()) return;
    } catch (_) {
      message =
          'El registro anterior sigue en revisión. Consulta tu cartera más tarde.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (!mounted || outcome == null) return;
    if (outcome == EnrollmentOutcome.resolutionAvailable) {
      setState(
        () => message =
            'No pudimos verificar el registro anterior. Intenta de nuevo en unos momentos.',
      );
      return;
    }
    if (outcome != EnrollmentOutcome.consentRequired) {
      setState(() => resolutionAvailable = false);
      await ref.read(savedCardsProvider.notifier).refresh();
      return;
    }
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Registro anterior cerrado'),
        content: const Text(
          'Confirmamos que el registro anterior se cerró sin enviarse a Mercado Pago. No se guardó ninguna tarjeta. ¿Deseas capturar tu tarjeta de nuevo?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Ahora no'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sí, capturar de nuevo'),
          ),
        ],
      ),
    );
    if (accepted == true && mounted) {
      await submit(replaceClosed: true);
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
                if (resolutionAvailable)
                  FilledButton(
                    onPressed: busy ? null : verifyPrevious,
                    child: Text(
                      busy ? 'Verificando…' : 'Verificar registro anterior',
                    ),
                  )
                else
                  FilledButton(
                    onPressed: consent && !busy ? () => submit() : null,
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
