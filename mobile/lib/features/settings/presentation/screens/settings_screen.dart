import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/config/app_config.dart';
import '../../../../shared/providers/core_providers.dart';
import '../../../../shared/widgets/inputs/app_inputs.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: const AppHeader(title: 'Configuración'),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text('Apariencia', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          AppRadioTile<ThemeMode>(
            value: ThemeMode.light,
            groupValue: themeMode,
            title: 'Claro',
            leading: const Icon(LucideIcons.sun, size: 18),
            onChanged: (m) => ref.read(themeModeProvider.notifier).setMode(m),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppRadioTile<ThemeMode>(
            value: ThemeMode.dark,
            groupValue: themeMode,
            title: 'Oscuro',
            leading: const Icon(LucideIcons.moon, size: 18),
            onChanged: (m) => ref.read(themeModeProvider.notifier).setMode(m),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppRadioTile<ThemeMode>(
            value: ThemeMode.system,
            groupValue: themeMode,
            title: 'Seguir al sistema',
            subtitle: 'Se adapta automáticamente a tu dispositivo.',
            leading: const Icon(LucideIcons.smartphone, size: 18),
            onChanged: (m) => ref.read(themeModeProvider.notifier).setMode(m),
          ),
          const SizedBox(height: AppSpacing.xxl),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: context.dulce.creamSurface,
              borderRadius: AppRadius.borderLg,
              border: Border.all(color: context.dulce.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Información de la aplicación',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Versión: 3.2.3+12',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Text(
                  'Entorno: ${switch (AppConfig.environment) {
                    AppEnvironment.development => 'Desarrollo',
                    AppEnvironment.staging => 'Staging (QA)',
                    AppEnvironment.demo => 'Demostración (Sandbox)',
                    AppEnvironment.production => 'Producción',
                    AppEnvironment.invalid => 'Inválido',
                  }}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Text(
                  'Servidor: ${AppConfig.apiBaseUrl}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class HelpAndLegalScreen extends StatelessWidget {
  const HelpAndLegalScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppHeader(title: 'Ayuda e información legal'),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          const _InfoCard(
            title: 'Soporte al cliente',
            body:
                'Para consultas sobre pedidos, transferencias SPEI o entregas, comunícate directamente con la sucursal asignada desde el detalle de tu pedido.',
          ),
          const SizedBox(height: AppSpacing.md),
          const _InfoCard(
            title: 'Aviso de privacidad',
            body:
                'Los textos legales definitivos (Aviso de Privacidad integral y Términos y Condiciones) deberán ser publicados y enlazados por la organización antes del lanzamiento en tiendas.',
          ),
          const SizedBox(height: AppSpacing.md),
          const _InfoCard(
            title: 'Comprobantes y facturación',
            body:
                'Los tickets emitidos en la aplicación son comprobantes comerciales internos y no constituyen CFDI timbrado.',
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.title, required this.body});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.dulce.creamSurface,
        borderRadius: AppRadius.borderLg,
        border: Border.all(color: context.dulce.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: AppSpacing.xs),
          Text(body, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
