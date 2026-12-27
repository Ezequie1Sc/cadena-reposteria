import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../../shared/widgets/inputs/app_inputs.dart';
import '../../domain/entities/auth_session.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_shell.dart';
import '../widgets/google_sign_in_button.dart';
import '../widgets/password_strength_meter.dart';

class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return PopScope(
      // Como raíz del flujo de acceso, «atrás» regresa a Login con la misma
      // transición del lienzo en lugar de cerrar la app.
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(AppRoutes.login);
      },
      child: AuthShell(
        key: AuthShell.sharedKey,
        mode: AuthShellMode.register,
        child: const _RegisterForm(key: ValueKey('auth-register-form')),
      ),
    );
  }
}

class _RegisterForm extends ConsumerStatefulWidget {
  const _RegisterForm({super.key});

  @override
  ConsumerState<_RegisterForm> createState() => _RegisterFormState();
}

class _RegisterFormState extends ConsumerState<_RegisterForm> {
  static const double _fieldGap = 10;

  final _formKey = GlobalKey<FormState>();
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _acceptedTerms = false;
  bool _submitting = false;
  bool _googleSubmitting = false;

  late final TapGestureRecognizer _termsTap = TapGestureRecognizer()
    ..onTap = () => context.push(AppRoutes.helpLegal);

  List<TextEditingController> get _controllers =>
      [_firstNameCtrl, _lastNameCtrl, _emailCtrl, _passwordCtrl, _confirmCtrl];

  @override
  void initState() {
    super.initState();
    for (final c in _controllers) {
      c.addListener(_refreshSubmitState);
    }
  }

  void _refreshSubmitState() {
    if (mounted) setState(() {});
  }

  /// Todos los campos son válidos (sin mostrar errores todavía).
  bool get _fieldsValid =>
      AppValidators.requiredField(_firstNameCtrl.text, label: 'Nombre') ==
          null &&
      AppValidators.requiredField(_lastNameCtrl.text, label: 'Apellido') ==
          null &&
      AppValidators.email(_emailCtrl.text) == null &&
      AppValidators.newPassword(_passwordCtrl.text) == null &&
      AppValidators.confirmPassword(_confirmCtrl.text, _passwordCtrl.text) ==
          null;

  bool get _canSubmit => _acceptedTerms && _fieldsValid && !_googleSubmitting;

  @override
  void dispose() {
    _termsTap.dispose();
    for (final c in _controllers) {
      c.removeListener(_refreshSubmitState);
    }
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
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
            // Teléfono opcional en backend: se agrega después desde Perfil.
            phone: null,
          );
      if (!mounted) return;
      TextInput.finishAutofillContext();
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
    final busy = _submitting || _googleSubmitting;

    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AuthPanelTitle('Crear cuenta'),
            const SizedBox(height: V5Spacing.xl),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: V5TextField(
                    controller: _firstNameCtrl,
                    label: 'Nombre',
                    hint: 'Nombre',
                    prefixIcon: LucideIcons.user,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.givenName],
                    validator: (v) =>
                        AppValidators.requiredField(v, label: 'Nombre'),
                    keyboardType: TextInputType.name,
                    textCapitalization: TextCapitalization.words,
                    showLabel: false,
                    dense: true,
                  ),
                ),
                const SizedBox(width: V5Spacing.md),
                Expanded(
                  child: V5TextField(
                    controller: _lastNameCtrl,
                    label: 'Apellido',
                    hint: 'Apellido',
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.familyName],
                    validator: (v) =>
                        AppValidators.requiredField(v, label: 'Apellido'),
                    keyboardType: TextInputType.name,
                    textCapitalization: TextCapitalization.words,
                    showLabel: false,
                    dense: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: _fieldGap),
            V5TextField(
              controller: _emailCtrl,
              label: 'Correo electrónico',
              hint: 'Correo electrónico',
              prefixIcon: LucideIcons.mail,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              validator: AppValidators.email,
              showLabel: false,
              dense: true,
            ),
            const SizedBox(height: _fieldGap),
            V5PasswordField(
              controller: _passwordCtrl,
              label: 'Contraseña',
              hint:
                  'Contraseña (mín. ${AppValidators.newPasswordMinLength} caracteres)',
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              validator: AppValidators.newPassword,
              // El medidor ya comunica la fortaleza: sin borde verde redundante.
              showValidState: false,
              showLabel: false,
              dense: true,
            ),
            PasswordStrengthMeter(
              controller: _passwordCtrl,
              minLength: AppValidators.newPasswordMinLength,
              context: [_firstNameCtrl, _lastNameCtrl, _emailCtrl],
            ),
            const SizedBox(height: _fieldGap),
            V5PasswordField(
              controller: _confirmCtrl,
              label: 'Confirmar contraseña',
              hint: 'Confirmar contraseña',
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              validator: (v) =>
                  AppValidators.confirmPassword(v, _passwordCtrl.text),
              onSubmitted: (_) {
                if (_canSubmit) _submit();
              },
              showLabel: false,
              dense: true,
              // Coincidencia en tiempo real una vez escrita la longitud de la
              // contraseña (evita errores prematuros).
              validateOnChange: true,
              liveMinLength:
                  _passwordCtrl.text.isEmpty ? 1 : _passwordCtrl.text.length,
              showValidIcon: true,
            ),
            const SizedBox(height: V5Spacing.sm),
            AppCheckbox(
              value: _acceptedTerms,
              onChanged: (v) => setState(() => _acceptedTerms = v ?? false),
              label: Text.rich(
                TextSpan(
                  text: 'Acepto los ',
                  style: V5Typography.caption.copyWith(
                    color: V5Colors.textSecondary(context),
                  ),
                  children: [
                    TextSpan(
                      text: 'términos y condiciones y el aviso de privacidad',
                      recognizer: _termsTap,
                      style: TextStyle(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? V5Colors.white
                            : V5Colors.burgundy,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                    const TextSpan(text: '.'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: V5Spacing.lg),
            V5PrimaryButton(
              label: 'Crear cuenta',
              isLoading: _submitting,
              // Deshabilitado hasta aceptar términos y completar campos válidos.
              onPressed: _canSubmit ? _submit : null,
            ),
            if (!AppConfig.isStaging) ...[
              const SizedBox(height: V5Spacing.xl),
              const AuthDividerLabel('Registrarse con'),
              const SizedBox(height: V5Spacing.lg),
              Center(
                child: V5Pressable(
                  enabled: !busy,
                  child: GoogleSignInButton(
                    compact: true,
                    isLoading: _googleSubmitting,
                    onPressed: _submitting ? null : _handleGoogleRegister,
                  ),
                ),
              ),
            ],
            const SizedBox(height: V5Spacing.sm),
            AuthFooterLink(
              prompt: '¿Ya tienes cuenta?',
              action: 'Inicia sesión',
              onTap: () => context.go(AppRoutes.login),
            ),
          ],
        ),
      ),
    );
  }
}
