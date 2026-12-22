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

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _acceptedTerms = false;
  bool _submitting = false;
  bool _googleSubmitting = false;

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || _googleSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_acceptedTerms) {
      AppToast.warning(
        context,
        'Aceptación requerida',
        'Confirma los términos y el aviso de privacidad para continuar.',
      );
      return;
    }

    final pending = ref.read(authProvider).pendingRedirectLocation;
    setState(() => _submitting = true);
    try {
      final email = _emailCtrl.text.trim();
      String? proof;
      if (AppConfig.supportsCustomerEmailVerification) {
        await ref
            .read(authRepositoryProvider)
            .requestCode(email, registration: true);
        if (!mounted) return;
        proof = await context.push<String>(AppRoutes.verifyEmail, extra: email);
        if (!mounted || proof == null) return;
      }
      await ref.read(authProvider.notifier).registerAndLogin(
            verification: proof,
            firstName: _firstNameCtrl.text,
            lastName: _lastNameCtrl.text,
            email: email,
            password: _passwordCtrl.text,
            phone: _phoneCtrl.text,
          );
      if (!mounted) return;
      AppToast.success(
        context,
        'Cuenta creada',
        'Bienvenido a DulceGestión.',
      );
      context.go(pending ?? AppRoutes.home);
    } on AppException catch (e) {
      if (mounted) {
        AppToast.error(
          context,
          'No pudimos crear tu cuenta',
          e.statusCode == 409
              ? 'Verifica si ya tienes una cuenta con ese correo.'
              : e.message,
        );
      }
    } catch (_) {
      if (mounted) {
        AppToast.error(
          context,
          'Error inesperado',
          'Intenta registrarte nuevamente en unos momentos.',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _handleGoogleRegister() async {
    if (_submitting || _googleSubmitting) return;
    if (!_acceptedTerms) {
      AppToast.warning(
        context,
        'Aceptación requerida',
        'Confirma los términos y el aviso de privacidad para continuar.',
      );
      return;
    }
    final pending = ref.read(authProvider).pendingRedirectLocation;
    setState(() => _googleSubmitting = true);
    try {
      await ref.read(authProvider.notifier).loginWithGoogle();
      if (!mounted) return;
      final profile = ref.read(authProvider).profile;
      AppToast.success(
        context,
        'Cuenta lista',
        'Accediste con tu cuenta de Google.',
      );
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
        'Registro con Google',
        'No se pudo completar el acceso con Google. Verifica tu conexión y vuelve a intentarlo.',
      );
    } catch (_) {
      if (mounted) {
        AppToast.error(
          context,
          'Registro con Google',
          'No pudimos completar el registro con Google. Intenta de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _googleSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;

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
                constraints: const BoxConstraints(maxWidth: 540),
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
                              height: 40,
                              semanticsLabel: 'DulceGestión',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          Text(
                            'Crea tu cuenta',
                            style: theme.textTheme.displaySmall?.copyWith(
                              color: cs.primary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Comienza a disfrutar momentos deliciosos',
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
                                Row(
                                  children: [
                                    Expanded(
                                      child: AppTextField(
                                        controller: _firstNameCtrl,
                                        hint: 'Nombre',
                                        prefixIcon: LucideIcons.user,
                                        textInputAction: TextInputAction.next,
                                        autofillHints: const [
                                          AutofillHints.givenName,
                                        ],
                                        validator: (v) =>
                                            AppValidators.requiredField(
                                          v,
                                          label: 'Nombre',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Expanded(
                                      child: AppTextField(
                                        controller: _lastNameCtrl,
                                        hint: 'Apellido',
                                        textInputAction: TextInputAction.next,
                                        autofillHints: const [
                                          AutofillHints.familyName,
                                        ],
                                        validator: (v) =>
                                            AppValidators.requiredField(
                                          v,
                                          label: 'Apellido',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.md),
                                AppTextField(
                                  controller: _emailCtrl,
                                  hint: 'Correo electrónico',
                                  prefixIcon: LucideIcons.mail,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.email],
                                  validator: AppValidators.email,
                                ),
                                const SizedBox(height: AppSpacing.md),
                                AppPhoneField(
                                  controller: _phoneCtrl,
                                  hint: 'Número de teléfono (opcional)',
                                  textInputAction: TextInputAction.next,
                                  validator:
                                      AppValidators.optionalRegistrationPhone,
                                ),
                                const SizedBox(height: AppSpacing.md),
                                AppPasswordField(
                                  controller: _passwordCtrl,
                                  hint: 'Contraseña (mín. 15 caracteres)',
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [
                                    AutofillHints.newPassword,
                                  ],
                                  validator: AppValidators.newPassword,
                                ),
                                const SizedBox(height: AppSpacing.md),
                                AppPasswordField(
                                  controller: _confirmCtrl,
                                  hint: 'Confirmar contraseña',
                                  textInputAction: TextInputAction.done,
                                  validator: (v) =>
                                      AppValidators.confirmPassword(
                                    v,
                                    _passwordCtrl.text,
                                  ),
                                  onSubmitted: (_) => _submit(),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                AppCheckbox(
                                  value: _acceptedTerms,
                                  onChanged: (v) => setState(
                                    () => _acceptedTerms = v ?? false,
                                  ),
                                  label: Text(
                                    'Acepto los términos y condiciones y el aviso de privacidad.',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.lg),
                                AppPrimaryButton(
                                  label: 'Crear cuenta',
                                  isLoading: _submitting,
                                  onPressed: _googleSubmitting ? null : _submit,
                                ),
                                const SizedBox(height: AppSpacing.md),
                                if (!AppConfig.isStaging)
                                  GoogleSignInButton(
                                    isLoading: _googleSubmitting,
                                    onPressed: _submitting
                                        ? null
                                        : _handleGoogleRegister,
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
                                  '¿Ya tienes cuenta?',
                                  style: theme.textTheme.bodySmall,
                                ),
                                AppTextButton(
                                  label: 'Inicia sesión',
                                  onPressed: () =>
                                      context.pushReplacement(AppRoutes.login),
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
