import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    // El router decide el destino al recibir el estado de sesión restaurado.
    WidgetsBinding.instance.deferFirstFrame();
    ref.read(authProvider.notifier).restoreSession();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.allowFirstFrame();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: AppColors.burgundy);
}
