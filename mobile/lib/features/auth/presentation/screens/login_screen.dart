import '../../../../core/config/app_config.dart';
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
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../../shared/widgets/images/app_images.dart';
import '../../../../shared/widgets/inputs/app_inputs.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../../domain/entities/auth_session.dart';
import '../providers/auth_provider.dart';
import '../widgets/google_sign_in_button.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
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
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Opacity(
            opacity: isDark ? 0.08 : 0.28,
            child: const AppSvgAsset(
              AppAssets.backgroundAuth,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
            ),
          ),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xxl,
                    AppSpacing.sm,
                    AppSpacing.xxl,
                    AppSpacing.xxxl,
                  ),
                  child: Form(
                    key: _formKey,
                    child: AutofillGroup(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Align(
                            alignment: Alignment.centerLeft,
                            child: AppBackButton(),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Center(
                            child: AppSvgAsset(
                              isDark
                                  ? AppAssets.logoInverse
                                  : AppAssets.logoWordmark,
                              height: 42,
                              semanticsLabel: 'DulceGestión',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          Text(
                            'Bienvenido de nuevo',
                            style: theme.textTheme.displaySmall?.copyWith(
                              color: cs.primary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Tus momentos dulces te esperan',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: context.dulce.textSecondary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          Container(
                            padding: const EdgeInsets.all(AppSpacing.xl),
                            decoration: BoxDecoration(
                              color: cs.surface,
                              borderRadius: AppRadius.borderXxl,
                              border: Border.all(color: context.dulce.border),
                              boxShadow: isDark
                                  ? AppShadows.cardDark
                                  : AppShadows.cardLight,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                AppTextField(
                                  controller: _emailCtrl,
                                  label: 'Correo electrónico',
                                  hint: 'correo@ejemplo.com',
                                  prefixIcon: LucideIcons.mail,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.email],
                                  validator: AppValidators.email,
                                ),
                                const SizedBox(height: AppSpacing.lg),
                                AppPasswordField(
                                  controller: _passwordCtrl,
                                  label: 'Contraseña',
                                  hint: 'Ingresa tu contraseña',
                                  textInputAction: TextInputAction.done,
                                  autofillHints: const [AutofillHints.password],
                                  validator: AppValidators.loginPassword,
                                  onSubmitted: (_) => _submit(),
                                ),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: AppTextButton(
                                    label: '¿Olvidaste tu contraseña?',
                                    onPressed: () =>
                                        context.push(AppRoutes.forgotPassword),
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                AppPrimaryButton(
                                  label: 'Iniciar sesión',
                                  isLoading: _submitting,
                                  onPressed: _googleSubmitting ? null : _submit,
                                ),
                                const SizedBox(height: AppSpacing.lg),
                                if (!AppConfig.isStaging)
                                  Row(
                                    children: [
                                      const Expanded(child: Divider()),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: AppSpacing.md,
                                        ),
                                        child: Text(
                                          'o continúa con',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ),
                                      const Expanded(child: Divider()),
                                    ],
                                  ),
                                const SizedBox(height: AppSpacing.lg),
                                if (!AppConfig.isStaging)
                                  GoogleSignInButton(
                                    isLoading: _googleSubmitting,
                                    onPressed: _submitting
                                        ? null
                                        : _handleGoogleSignIn,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          Center(
                            child: Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '¿No tienes cuenta?',
                                  style: theme.textTheme.bodySmall,
                                ),
                                AppTextButton(
                                  label: 'Regístrate',
                                  onPressed: () => context
                                      .pushReplacement(AppRoutes.register),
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
            ),
          ),
        ],
      ),
    );
  }
}
