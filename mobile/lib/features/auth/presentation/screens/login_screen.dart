import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../domain/entities/auth_session.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_shell.dart';
import '../widgets/google_sign_in_button.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      key: AuthShell.sharedKey,
      mode: AuthShellMode.login,
      child: const _LoginForm(key: ValueKey('auth-login-form')),
    );
  }
}

/// Aviso de catálogo para invitados. Retirado de la interfaz de Login en
/// V5.0; se conserva para reactivarlo cuando el backend exponga un catálogo
/// público ([AppConfig.supportsPublicGuestCatalog]).
Future<void> showGuestCatalogNotice(BuildContext context) async {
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
            context.go(AppRoutes.register);
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        AppOutlinedButton(
          label: 'Iniciar sesión',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
}

class _LoginForm extends ConsumerStatefulWidget {
  const _LoginForm({super.key});

  @override
  ConsumerState<_LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends ConsumerState<_LoginForm> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _submitting = false;
  bool _googleSubmitting = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || _googleSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _submitting = true);
    try {
      final pending = ref.read(authProvider).pendingRedirectLocation;
      await ref.read(authProvider.notifier).login(
            email: _emailCtrl.text,
            password: _passwordCtrl.text,
          );
      if (!mounted) return;
      AppToast.success(context, 'Sesión iniciada', 'Bienvenido de nuevo.');
      context.go(pending ?? AppRoutes.home);
    } on AppException catch (e) {
      if (mounted) {
        AppToast.error(
          context,
          'No pudimos iniciar sesión',
          e.statusCode == 401
              ? 'Verifica tu correo y contraseña.'
              : 'Verifica tu conexión y los datos de acceso.',
        );
      }
    } catch (_) {
      if (mounted) {
        AppToast.error(
          context,
          'Error de acceso',
          'Verifica tu conexión e intenta nuevamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _handleGoogleSignIn() async {
    if (_submitting || _googleSubmitting) return;
    setState(() => _googleSubmitting = true);
    try {
      final pending = ref.read(authProvider).pendingRedirectLocation;
      await ref.read(authProvider.notifier).loginWithGoogle();
      if (!mounted) return;
      final profile = ref.read(authProvider).profile;
      AppToast.success(context, 'Sesión iniciada', 'Bienvenido con Google.');
      if (profile != null &&
          (profile.firstName.trim().isEmpty ||
              profile.lastName.trim().isEmpty)) {
        context.go(AppRoutes.editProfile);
      } else {
        context.go(pending ?? AppRoutes.home);
      }
    } on GoogleAccountLinkRequired catch (linkReq) {
      if (!mounted) return;
      final notifier = ref.read(authProvider.notifier);
      final credentials = await GoogleAccountLinkDialog.show(
        context: context,
        suggestedEmail: linkReq.email ?? _emailCtrl.text.trim(),
        serverMessage: linkReq.message,
      );
      if (credentials == null || !mounted) {
        notifier.cancelGoogleLink(linkReq);
        return;
      }
      try {
        final pending = ref.read(authProvider).pendingRedirectLocation;
        await ref.read(authProvider.notifier).linkGoogleWithCredentials(
              email: credentials.email,
              password: credentials.password,
              request: linkReq,
            );
        if (!mounted) return;
        AppToast.success(
          context,
          'Cuenta vinculada',
          'Tu cuenta de Google quedó vinculada correctamente.',
        );
        context.go(pending ?? AppRoutes.home);
      } on AppException catch (e) {
        if (mounted && e.code != 'google_cancelled') {
          AppToast.error(
            context,
            'No se pudo vincular',
            'Verifica tus credenciales e intenta nuevamente.',
          );
        }
      } catch (_) {
        if (mounted) {
          AppToast.error(context, 'No se pudo vincular', 'Intenta nuevamente.');
        }
      }
    } on AppException catch (e) {
      if (!mounted) return;
      if (e.code == 'google_cancelled') return;
      AppToast.error(
        context,
        'Acceso con Google',
        'No se pudo completar el acceso con Google. Verifica tu conexión y vuelve a intentarlo.',
      );
    } catch (_) {
      if (mounted) {
        AppToast.error(
          context,
          'Acceso con Google',
          'No pudimos completar el acceso con Google. Intenta de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _googleSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final busy = _submitting || _googleSubmitting;

    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AuthPanelTitle('Iniciar sesión'),
            const SizedBox(height: V5Spacing.xxl),
            V5TextField(
              controller: _emailCtrl,
              label: 'Correo electrónico',
              hint: 'correo@ejemplo.com',
              prefixIcon: LucideIcons.mail,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              validator: AppValidators.email,
            ),
            const SizedBox(height: V5Spacing.lg),
            V5PasswordField(
              controller: _passwordCtrl,
              label: 'Contraseña',
              hint: 'Ingresa tu contraseña',
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              validator: AppValidators.loginPassword,
              onSubmitted: (_) => _submit(),
              showValidState: false,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => context.push(AppRoutes.forgotPassword),
                style: TextButton.styleFrom(
                  foregroundColor: isDark ? V5Colors.white : V5Colors.burgundy,
                  padding: const EdgeInsets.symmetric(
                    horizontal: V5Spacing.xs,
                    vertical: V5Spacing.sm,
                  ),
                  textStyle: V5Typography.caption.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: const Text('¿Olvidaste tu contraseña?'),
              ),
            ),
            const SizedBox(height: V5Spacing.sm),
            V5PrimaryButton(
              label: 'Iniciar sesión',
              isLoading: _submitting,
              onPressed: _googleSubmitting ? null : _submit,
            ),
            if (!AppConfig.isStaging) ...[
              const SizedBox(height: V5Spacing.xxl),
              const AuthDividerLabel('Iniciar sesión con'),
              const SizedBox(height: V5Spacing.lg),
              Center(
                child: V5Pressable(
                  enabled: !busy,
                  child: GoogleSignInButton(
                    compact: true,
                    isLoading: _googleSubmitting,
                    onPressed: _submitting ? null : _handleGoogleSignIn,
                  ),
                ),
              ),
            ],
            const SizedBox(height: V5Spacing.lg),
            AuthFooterLink(
              prompt: '¿No tienes cuenta?',
              action: 'Regístrate',
              onTap: () => context.go(AppRoutes.register),
            ),
          ],
        ),
      ),
    );
  }
}
