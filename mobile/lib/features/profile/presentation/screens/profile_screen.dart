import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_shadows.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../../shared/widgets/images/app_images.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(authProvider).profile;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: const AppHeader(title: 'Mi perfil', showBack: false),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: AppRadius.borderXxl,
              border: Border.all(color: context.dulce.border),
              boxShadow: isDark ? AppShadows.cardDark : AppShadows.cardLight,
            ),
            child: Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: cs.primary,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: profile != null && profile.firstName.isNotEmpty
                      ? Text(
                          profile.firstName[0].toUpperCase(),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: cs.onPrimary,
                          ),
                        )
                      : AppSvgAsset(
                          AppAssets.userPlaceholder,
                          width: 28,
                          height: 28,
                          color: cs.onPrimary,
                          excludeFromSemantics: true,
                        ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile?.fullName ?? 'Cliente',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: cs.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        profile?.email ?? 'Cuenta de cliente',
                        style: theme.textTheme.bodySmall,
                      ),
                      if (profile?.phone != null && profile!.phone!.isNotEmpty)
                        Text(
                          profile.phone!,
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                Material(
                  color: context.dulce.searchFill,
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: 'Editar perfil',
                    onPressed: () => context.push(AppRoutes.editProfile),
                    icon: Icon(LucideIcons.pencil, size: 18, color: cs.primary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          _ProfileSection(
            title: 'MI CUENTA',
            items: [
              _ProfileTile(
                icon: LucideIcons.receipt,
                title: 'Mis pedidos',
                onTap: () => context.go(AppRoutes.orders),
              ),
              _ProfileTile(
                icon: LucideIcons.mapPin,
                title: 'Mis direcciones',
                onTap: () => context.push(AppRoutes.addresses),
              ),
              if (AppConfig.offersSavedCards)
                _ProfileTile(
                  icon: LucideIcons.creditCard,
                  title: 'Mis tarjetas',
                  onTap: () => context.push(AppRoutes.savedCards),
                ),
              _ProfileTile(
                icon: LucideIcons.heart,
                title: 'Favoritos',
                onTap: () => context.push(AppRoutes.favorites),
              ),
              _ProfileTile(
                icon: LucideIcons.store,
                title: 'Sucursales',
                onTap: () => context.push(AppRoutes.branches),
              ),
              _ProfileTile(
                icon: LucideIcons.bell,
                title: 'Notificaciones',
                onTap: () => context.push(AppRoutes.notifications),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          _ProfileSection(
            title: 'PREFERENCIAS Y SEGURIDAD',
            items: [
              _ProfileTile(
                icon: LucideIcons.shield,
                title: 'Seguridad y sesiones',
                onTap: () => context.push(AppRoutes.security),
              ),
              _ProfileTile(
                icon: LucideIcons.slidersHorizontal,
                title: 'Configuración y tema',
                onTap: () => context.push(AppRoutes.settings),
              ),
              _ProfileTile(
                icon: LucideIcons.helpCircle,
                title: 'Ayuda e información legal',
                onTap: () => context.push(AppRoutes.helpLegal),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxl),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: cs.primary,
              side: BorderSide(color: cs.primary, width: 1.25),
            ),
            onPressed: () async {
              final ok = await AppConfirmationDialog.show(
                context: context,
                title: 'Cerrar sesión',
                message: 'Se cerrará tu sesión segura en este dispositivo.',
                confirmLabel: 'Cerrar sesión',
                destructive: true,
              );
              if (!ok) return;
              await ref.read(authProvider.notifier).logout();
              if (context.mounted) {
                AppToast.info(context, 'Sesión cerrada', 'Hasta pronto.');
                context.go(AppRoutes.login);
              }
            },
            icon: const Icon(LucideIcons.logOut, size: 18),
            label: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
  }
}

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({required this.title, required this.items});
  final String title;
  final List<Widget> items;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(
            title,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  letterSpacing: 1.0,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        DecoratedBox(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: AppRadius.borderXxl,
            border: Border.all(color: context.dulce.border),
            boxShadow: isDark ? AppShadows.cardDark : AppShadows.cardLight,
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: AppRadius.borderXxl,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: List.generate(items.length, (i) {
                return Column(
                  children: [
                    items[i],
                    if (i < items.length - 1)
                      const Divider(height: 1, indent: 64),
                  ],
                );
              }),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: context.dulce.searchFill,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 18, color: cs.primary),
      ),
      title: Text(
        title,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
      ),
      trailing: Icon(
        LucideIcons.chevronRight,
        size: 18,
        color: cs.primary,
      ),
      onTap: onTap,
    );
  }
}
