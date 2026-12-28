import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/theme/v5_design_system.dart';
import '../../../orders/presentation/widgets/orders_ui.dart';
import '../widgets/bank_card_face.dart';
import '../../../../shared/widgets/feedback/staging_environment_banner.dart';
import '../../data/financial_coordinator.dart';
import '../providers/saved_cards_provider.dart';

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
  Widget build(BuildContext context) {
    final accent = OrderColors.accent(context);
    final secondary = V5Colors.textSecondary(context);
    return Scaffold(
      backgroundColor: OrderColors.background(context),
      appBar: const OrdersTopBar(title: 'Agregar tarjeta'),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const StagingEnvironmentBanner(
                    isFinancialFlow: true,
                    compact: true,
                  ),
                  const SizedBox(height: 14),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: V5Motion.resolve(context, V5Motion.medium),
                    curve: V5Motion.decelerate,
                    builder: (_, t, child) => Opacity(
                      opacity: t,
                      child: Transform.translate(
                        offset: Offset(0, 14 * (1 - t)),
                        child: child,
                      ),
                    ),
                    child: const BankCardFace(holderLabel: 'TITULAR'),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Visa · Mastercard',
                    style: V5Typography.body.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: V5Colors.textPrimary(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Número, titular, vencimiento y código de seguridad se capturan en el formulario protegido de Mercado Pago. DulceGestión nunca recibe ni guarda el número completo ni el CVV. Guardar la tarjeta no autoriza un cobro.',
                    style: V5Typography.caption.copyWith(color: secondary),
                  ),
                  const SizedBox(height: 12),
                  Material(
                    color: OrderColors.surface(context),
                    borderRadius: BorderRadius.circular(14),
                    child: CheckboxListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: V5Colors.burgundy,
                      value: consent,
                      onChanged: busy
                          ? null
                          : (v) => setState(() => consent = v == true),
                      title: Text(
                        'Guardar tarjeta para futuras compras',
                        style: V5Typography.body.copyWith(
                          color: V5Colors.textPrimary(context),
                        ),
                      ),
                    ),
                  ),
                  if (message != null) ...[
                    const SizedBox(height: 10),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        message!,
                        style: V5Typography.caption.copyWith(
                          color: OrderColors.warning,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (resolutionAvailable)
                    V5PrimaryButton(
                      label:
                          busy ? 'Verificando…' : 'Verificar registro anterior',
                      isLoading: busy,
                      onPressed: verifyPrevious,
                    )
                  else
                    V5PrimaryButton(
                      label:
                          busy ? 'Verificando…' : 'Continuar con Mercado Pago',
                      isLoading: busy,
                      onPressed: consent ? () => submit() : null,
                    ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(LucideIcons.lock, size: 14, color: accent),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Procesamiento seguro con Mercado Pago',
                          style:
                              V5Typography.caption.copyWith(color: secondary),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
