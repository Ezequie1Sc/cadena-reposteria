import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_durations.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/utils/money.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';

class OrderConfirmationScreen extends StatelessWidget {
  const OrderConfirmationScreen({
    super.key,
    required this.orderId,
    required this.paymentMethod,
    required this.total,
    required this.modality,
  });

  final int orderId;
  final String paymentMethod;
  final Money total;
  final String modality;

  @override
  Widget build(BuildContext context) {
    final isSpei = paymentMethod == 'SPEI';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.xl),
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.85, end: 1.0),
                  duration:
                      AppDurations.resolve(context, AppDurations.confirmation),
                  curve: Curves.easeOutBack,
                  builder: (_, scale, child) =>
                      Transform.scale(scale: scale, child: child),
                  child: Center(
                    child: Image.asset(
                      AppAssets.chefOrderSuccess,
                      height: 176,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Pedido registrado',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  isSpei
                      ? 'Tu pedido #$orderId fue registrado con pago SPEI pendiente. Registra tu referencia bancaria para que el personal de sucursal verifique el abono.'
                      : 'Tu pedido #$orderId fue registrado con pago contra entrega. El pago en efectivo se registrará al recibir tu pedido.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: context.dulce.textSecondary,
                      ),
                ),
                const SizedBox(height: AppSpacing.xl),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  decoration: BoxDecoration(
                    color: context.dulce.creamSurface,
                    borderRadius: AppRadius.borderLg,
                    border: Border.all(color: context.dulce.border),
                  ),
                  child: Column(
                    children: [
                      OverflowBar(
                        alignment: MainAxisAlignment.spaceBetween,
                        spacing: AppSpacing.sm,
                        children: [
                          const Text('Número de pedido'),
                          Text(
                            '#$orderId',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      OverflowBar(
                        alignment: MainAxisAlignment.spaceBetween,
                        spacing: AppSpacing.sm,
                        children: [
                          const Text('Total'),
                          PriceText(money: total, includeCurrencyCode: true),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      const OverflowBar(
                        alignment: MainAxisAlignment.spaceBetween,
                        spacing: AppSpacing.sm,
                        children: [
                          Text('Estado del pago'),
                          PaymentStatusBadge(status: 'PENDIENTE'),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xxl),
                if (isSpei) ...[
                  AppPrimaryButton(
                    label: 'Registrar referencia SPEI',
                    icon: LucideIcons.landmark,
                    onPressed: () => context.push(
                      AppRoutes.speiPayment(orderId),
                      extra: total.toApiDecimal(),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                AppOutlinedButton(
                  label: 'Ver mi pedido',
                  onPressed: () => context.go(AppRoutes.orderDetail(orderId)),
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextButton(
                  label: 'Volver al inicio',
                  onPressed: () => context.go(AppRoutes.home),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
