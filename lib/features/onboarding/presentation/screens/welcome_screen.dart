import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_durations.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/images/app_images.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppDurations.screen,
    )..forward();
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _slide = Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleGuestNotice() async {
    await AppBottomSheet.show<void>(
      context: context,
      title: 'Acceso al catálogo en vivo',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.shieldCheck,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  'Para consultar existencias reales por sucursal y realizar pedidos, el servidor de DulceGestión requiere iniciar sesión con una cuenta de cliente.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          AppPrimaryButton(
            label: 'Crear cuenta gratis',
            onPressed: () {
              Navigator.of(context).pop();
              context.push(AppRoutes.register);
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          AppOutlinedButton(
            label: 'Iniciar sesión',
            onPressed: () {
              Navigator.of(context).pop();
              context.push(AppRoutes.login);
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isDark = theme.brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final isWide = size.width >= 700;

    final heroPanel = Stack(
      fit: StackFit.expand,
      children: [
        Opacity(
          opacity: isDark ? 0.10 : 0.35,
          child: const AppSvgAsset(
            AppAssets.backgroundWelcome,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
          ),
        ),
        Column(
          children: [
            const SizedBox(height: AppSpacing.xl),
            AppSvgAsset(
              isDark ? AppAssets.logoInverse : AppAssets.logoWordmark,
              height: 44,
              semanticsLabel: 'DulceGestión',
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Image.asset(
                    AppAssets.chefWelcome,
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );

    final actionPanel = SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xxl,
        AppSpacing.lg,
        AppSpacing.xxl,
        AppSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'La felicidad tiene un sabor.',
            style: theme.textTheme.displaySmall?.copyWith(
              color: cs.primary,
              height: 1.12,
            ),
          ),
          const SizedBox(height: AppSpacing.sm + 2),
          Text(
            'Descubre nuestros postres artesanales, consulta existencias por sucursal y disfruta tus favoritos sin salir de casa.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: context.dulce.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
          AppPrimaryButton(
            label: 'Crear cuenta',
            onPressed: () => context.push(AppRoutes.register),
          ),
          const SizedBox(height: AppSpacing.md),
          AppOutlinedButton(
            label: 'Iniciar sesión',
            onPressed: () => context.push(AppRoutes.login),
          ),
          const SizedBox(height: AppSpacing.md),
          Center(
            child: AppTextButton(
              label: 'Continuar como invitado',
              color: cs.primary,
              onPressed: _handleGuestNotice,
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: FadeTransition(
          opacity: reduceMotion ? const AlwaysStoppedAnimation(1.0) : _fade,
          child: SlideTransition(
            position: reduceMotion
                ? const AlwaysStoppedAnimation(Offset.zero)
                : _slide,
            child: Flex(
              direction: isWide ? Axis.horizontal : Axis.vertical,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: isWide ? 5 : 5, child: heroPanel),
                Expanded(flex: isWide ? 5 : 5, child: actionPanel),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
