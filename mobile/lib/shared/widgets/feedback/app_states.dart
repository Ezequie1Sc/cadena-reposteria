import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme_extensions.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/errors/app_exception.dart';
import '../buttons/app_buttons.dart';

class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.illustrationAsset,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? illustrationAsset;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final illustrationSize = (screenHeight * 0.24).clamp(120.0, 188.0);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (illustrationAsset != null)
                Image.asset(
                  illustrationAsset!,
                  height: illustrationSize,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                )
              else
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: context.dulce.creamSurface,
                    shape: BoxShape.circle,
                    border: Border.all(color: context.dulce.border),
                  ),
                  child: Icon(
                    icon,
                    size: 30,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: context.dulce.textSecondary,
                    ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: AppSpacing.xl),
                SizedBox(
                  width: 240,
                  child: AppPrimaryButton(
                    label: actionLabel!,
                    onPressed: onAction,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class AppErrorView extends StatelessWidget {
  static String describe(Object error) => error is AppException
      ? error.message
      : 'No pudimos cargar la información. Inténtalo de nuevo.';

  const AppErrorView({
    super.key,
    required this.message,
    this.title = 'Ocurrió un problema',
    this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return AppEmptyState(
      icon: LucideIcons.alertCircle,
      illustrationAsset: AppAssets.chefConnectionError,
      title: title,
      message: message,
      actionLabel: onRetry != null ? 'Reintentar' : null,
      onAction: onRetry,
    );
  }
}

class AppOfflineView extends StatelessWidget {
  const AppOfflineView({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return AppEmptyState(
      icon: LucideIcons.wifiOff,
      illustrationAsset: AppAssets.chefConnectionError,
      title: 'Sin conexión a internet',
      message:
          'Revisa tu conexión e intenta nuevamente para consultar el catálogo actualizado.',
      actionLabel: onRetry != null ? 'Reintentar' : null,
      onAction: onRetry,
    );
  }
}

class AppRetryView extends AppErrorView {
  const AppRetryView({
    super.key,
    required super.message,
    required super.onRetry,
  });
}
