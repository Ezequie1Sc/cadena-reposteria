import 'package:dulcegestion_mobile/shared/widgets/loading/app_skeletons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/utils/money.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/providers/core_providers.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../checkout/presentation/providers/checkout_provider.dart';
import '../../../orders/presentation/providers/orders_provider.dart';

class SpeiPaymentScreen extends ConsumerStatefulWidget {
  const SpeiPaymentScreen({
    super.key,
    required this.orderId,
    required this.amount,
  });
  final int orderId;
  final Money amount;
  @override
  ConsumerState<SpeiPaymentScreen> createState() => _SpeiPaymentScreenState();
}

class _SpeiPaymentScreenState extends ConsumerState<SpeiPaymentScreen> {
  final form = GlobalKey<FormState>();
  final reference = TextEditingController();
  bool busy = false;
  @override
  void dispose() {
    reference.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final account = ref.read(authProvider).profile?.id;
    if (account == null || busy || !form.currentState!.validate()) return;
    final text = reference.text.trim();
    setState(() => busy = true);
    final storage = ref.read(secureStorageServiceProvider);
    final slot =
        'spei.${Uri.encodeComponent(AppConfig.apiBaseUrl)}.$account.${widget.orderId}';
    bool current() => mounted && ref.read(authProvider).profile?.id == account;
    try {
      final order = await ref
          .read(ordersRepositoryProvider)
          .getOrderTracking(widget.orderId);
      if (!mounted || !current()) return;
      if (!order.needsSpeiReference ||
          order.orderId != widget.orderId ||
          !ref.read(transferInstructionsProvider).valid) {
        context.go(AppRoutes.orderDetail(widget.orderId));
        return;
      }
      final key = await storage.readReference(slot) ?? const Uuid().v4();
      await storage.writeReference(slot, key);
      if (!mounted || !current()) return;
      await ref.read(checkoutRepositoryProvider).registerSpeiPayment(
            orderId: order.orderId,
            amount: order.total,
            reference: text,
            idempotencyKey: key,
          );
      if (!mounted || !current()) return;
      ref.invalidate(orderTrackingProvider(widget.orderId));
      ref.invalidate(activeOrdersProvider);
      AppToast.info(
        context,
        'Referencia registrada',
        'Consulta la verificación en tu pedido.',
      );
      context.go(AppRoutes.orderDetail(widget.orderId));
    } catch (_) {
      if (mounted && current()) {
        AppToast.error(
          context,
          'Transferencia por verificar',
          'Consulta el pedido antes de reintentar con la misma referencia.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bank = ref.watch(transferInstructionsProvider);
    final tracking = ref.watch(orderTrackingProvider(widget.orderId));
    final order = tracking.valueOrNull;
    final canPay = bank.valid &&
        order != null &&
        order.orderId == widget.orderId &&
        order.needsSpeiReference;
    return Scaffold(
      appBar: AppBar(title: const Text('Transferencia SPEI')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Form(
              key: form,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (canPay) ...[
                    PriceText(
                      money: order.total,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const Text('Pendiente de verificación'),
                    const Divider(height: 28),
                    for (final item in {
                      'Beneficiario': bank.beneficiary,
                      'Banco': bank.bank,
                      'CLABE': bank.clabe,
                      'Concepto': bank.conceptFor(order.orderId),
                      'Importe': order.total.toApiDecimal(),
                    }.entries)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(item.key),
                        subtitle: SelectableText(item.value),
                        trailing: IconButton(
                          tooltip: 'Copiar ${item.key}',
                          icon: const Icon(Icons.copy_outlined),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(
                                text: item.value,
                              ),
                            );
                            if (context.mounted) {
                              AppToast.success(
                                context,
                                'Copiado',
                              );
                            }
                          },
                        ),
                      ),
                    const Divider(height: 28),
                    TextFormField(
                      controller: reference,
                      enabled: !busy,
                      maxLength: 255,
                      validator: AppValidators.reference,
                      decoration: const InputDecoration(
                        labelText: 'Clave de rastreo o referencia',
                      ),
                    ),
                    FilledButton(
                      onPressed: busy ? null : submit,
                      child: Text(
                        busy ? 'Registrando…' : 'Registrar transferencia',
                      ),
                    ),
                  ] else if (bank.valid && order == null && tracking.isLoading)
                    const SpeiInstructionsSkeleton()
                  else
                    Text(
                      !bank.valid
                          ? 'Las instrucciones bancarias aún no están disponibles.'
                          : tracking.isLoading
                              ? 'Consultando el pedido…'
                              : tracking.hasError
                                  ? 'No pudimos consultar el pedido.'
                                  : 'Consulta el estado del pago en tu pedido.',
                    ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => context.go(
                              AppRoutes.orderDetail(
                                widget.orderId,
                              ),
                            ),
                    child: const Text('Consultar pedido'),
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
