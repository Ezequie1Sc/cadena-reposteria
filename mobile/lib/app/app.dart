import '../shared/widgets/loading/app_skeletons.dart';
import '../features/auth/presentation/providers/auth_provider.dart';
import '../features/payments/presentation/providers/saved_cards_provider.dart';
import '../core/config/app_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../shared/providers/core_providers.dart';
import 'localization/app_localizations.dart';
import 'localization/app_localizations_gen.dart' as generated;
import 'router/app_router.dart';
import 'theme/app_theme.dart';

class DulceGestionApp extends ConsumerWidget {
  const DulceGestionApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(authProvider, (previous, next) {
      final wallet = ref.read(savedCardsProvider.notifier);
      wallet.reset();
      if (next.isAuthenticated) wallet.refresh();
    });
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'DulceGestión',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      locale: const Locale('es', 'MX'),
      supportedLocales: const [
        Locale('es', 'MX'),
        Locale('en'),
      ],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        generated.AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => V5ShimmerScope(
        child: AppConfig.usesSandboxBackend
            ? Banner(
                message: 'DEMO',
                location: BannerLocation.topEnd,
                color: const Color(0xff6d0d1a),
                child: child,
              )
            : child!,
      ),
      routerConfig: router,
    );
  }
}
