import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/inputs/app_inputs.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';

/// Verificación de correo con ilustración oficial de la mascota.
/// En FastAPI V3.4.0 la verificación por correo para clientes aún no está habilitada
/// (`AppConfig.supportsCustomerEmailVerification == false`), por lo que nunca simula
/// envíos ni códigos falsos.
class EmailVerificationScreen extends StatefulWidget {
  const EmailVerificationScreen({super.key, required this.email});
  final String email;

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  String _code = '';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: const AppHeader(title: 'Verificar correo'),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LinearProgressIndicator(
                    value: 1.0,
                    backgroundColor: context.dulce.border,
                    color: cs.primary,
                    minHeight: 4,
                    borderRadius: AppRadius.borderPill,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'PASO 2 DE 2',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Center(
                    child: Image.asset(
                      AppAssets.chefEmailVerification,
                      height: 164,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Verifica tu correo',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    AppConfig.supportsCustomerEmailVerification
                        ? 'Te enviamos un código de 6 dígitos a ${widget.email}.'
                        : 'La verificación por código para cuentas de cliente aún no está habilitada en el servidor actual (FastAPI V3.4.0). Tu cuenta queda activa al completar el registro.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: context.dulce.textSecondary,
                        ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  AppOtpField(
                    enabled: AppConfig.supportsCustomerEmailVerification,
                    onChanged: (v) => setState(() => _code = v),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  AppPrimaryButton(
                    label: AppConfig.supportsCustomerEmailVerification
                        ? 'Verificar correo'
                        : 'Entendido',
                    onPressed: AppConfig.supportsCustomerEmailVerification &&
                            _code.length < 6
                        ? null
                        : () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: context.dulce.creamSurface,
                      borderRadius: AppRadius.borderMd,
                      border: Border.all(color: context.dulce.border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.lock,
                          size: 16,
                          color: context.dulce.textSecondary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            'Nunca compartas tus códigos de acceso con nadie.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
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

class ForgotPasswordScreen extends StatelessWidget {
  const ForgotPasswordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppHeader(title: 'Recuperar contraseña'),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Image.asset(
                      AppAssets.chefPasswordRecovery,
                      height: 170,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Text(
                    'Recuperación por correo pendiente en servidor',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'La versión actual del backend de DulceGestión (FastAPI V3.4.0) todavía no cuenta con envío público de códigos de recuperación por correo para clientes.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: context.dulce.textSecondary,
                        ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: context.dulce.creamSurface,
                      borderRadius: AppRadius.borderMd,
                      border: Border.all(color: context.dulce.border),
                    ),
                    child: Text(
                      'Si ya tienes sesión iniciada, puedes actualizar tu contraseña desde Perfil → Seguridad → Cambiar contraseña.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  AppPrimaryButton(
                    label: 'Volver a iniciar sesión',
                    onPressed: () => Navigator.of(context).maybePop(),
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
