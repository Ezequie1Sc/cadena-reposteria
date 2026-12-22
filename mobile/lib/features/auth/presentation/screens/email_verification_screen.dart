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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../providers/auth_provider.dart';

class EmailVerificationScreen extends StatelessWidget {
  const EmailVerificationScreen({super.key, required this.email});
  final String email;

  @override
  Widget build(BuildContext context) =>
      _EmailCodeForm(registrationEmail: email);
}

class ForgotPasswordScreen extends StatelessWidget {
  const ForgotPasswordScreen({super.key});

  @override
  Widget build(BuildContext context) => const _EmailCodeForm();
}

class _EmailCodeForm extends ConsumerStatefulWidget {
  const _EmailCodeForm({this.registrationEmail});
  final String? registrationEmail;

  @override
  ConsumerState<_EmailCodeForm> createState() => _EmailCodeFormState();
}

class _EmailCodeFormState extends ConsumerState<_EmailCodeForm> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool get _signup => widget.registrationEmail != null;
  String get _address => widget.registrationEmail ?? _email.text.trim();
  bool _busy = false;
  bool _sent = false;
  int _generation = 0;
  String _code = '';
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit({bool send = false}) async {
    if (_busy || (!send && !_form.currentState!.validate())) return;
    if (send && AppValidators.email(_address) != null) {
      _form.currentState!.validate();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(authRepositoryProvider);
      if (send) {
        await repo.requestCode(_address, registration: _signup);
        if (!mounted) return;
        setState(() {
          _sent = true;
          _generation++;
          _code = '';
        });
        AppToast.success(
          context,
          'Solicitud recibida',
          'Revisa tu correo y la carpeta de spam.',
        );
      } else if (_signup) {
        final proof = await repo.verifyEmail(_address, _code);
        if (mounted) Navigator.of(context).pop(proof);
      } else {
        await repo.resetCustomerPassword(_address, _code, _password.text);
        if (!mounted) return;
        AppToast.success(
          context,
          'Contraseña actualizada',
          'Inicia sesión con tu nueva contraseña.',
        );
        await Navigator.of(context).maybePop();
      }
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'No pudimos completar la solicitud. Intenta de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _signup
        ? AppConfig.supportsCustomerEmailVerification
        : AppConfig.supportsCustomerPublicPasswordReset;
    final enterCode = _signup || _sent;
    final title = _signup ? 'Verificar correo' : 'Recuperar contraseña';
    return Scaffold(
      appBar: AppHeader(title: title),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_signup) ...[
                      LinearProgressIndicator(
                        value: 1,
                        backgroundColor: context.dulce.border,
                        borderRadius: AppRadius.borderPill,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'PASO 2 DE 2',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                    Image.asset(
                      _signup
                          ? AppAssets.chefEmailVerification
                          : AppAssets.chefPasswordRecovery,
                      height: 164,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (!enabled)
                      const Text(
                        'Esta opción no está disponible en este entorno.',
                      )
                    else ...[
                      if (!_signup && !_sent)
                        AppTextField(
                          controller: _email,
                          label: 'Correo electrónico',
                          enabled: !_busy,
                          validator: AppValidators.email,
                          keyboardType: TextInputType.emailAddress,
                        ),
                      if (enterCode) ...[
                        Text(
                          _signup
                              ? 'Escribe el código enviado a $_address. Vence en 10 minutos.'
                              : 'Si corresponde, recibirás un código en $_address. Vence en 10 minutos.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: 306,
                            child: AppOtpField(
                              key: ValueKey(_generation),
                              enabled: !_busy,
                              onChanged: (v) => setState(() => _code = v),
                            ),
                          ),
                        ),
                        if (!_signup) ...[
                          const SizedBox(height: AppSpacing.md),
                          AppPasswordField(
                            controller: _password,
                            label: 'Nueva contraseña',
                            validator: AppValidators.newPassword,
                          ),
                          AppPasswordField(
                            controller: _confirm,
                            label: 'Confirmar contraseña',
                            validator: (value) => AppValidators.confirmPassword(
                              value,
                              _password.text,
                            ),
                          ),
                        ],
                      ],
                      if (_error != null)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      const SizedBox(height: AppSpacing.lg),
                      AppPrimaryButton(
                        label: !enterCode
                            ? 'Enviar código'
                            : _signup
                                ? 'Verificar correo'
                                : 'Guardar contraseña',
                        isLoading: _busy,
                        onPressed: _busy || (enterCode && _code.length != 6)
                            ? null
                            : () => _submit(send: !enterCode),
                      ),
                      if (enterCode) ...[
                        TextButton(
                          onPressed: _busy ? null : () => _submit(send: true),
                          child: const Text('Reenviar código'),
                        ),
                        if (!_signup)
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => setState(() {
                                      _sent = false;
                                      _error = null;
                                      _code = '';
                                    }),
                            child: const Text('Cambiar correo'),
                          ),
                        const Icon(LucideIcons.lock, size: 16),
                        const Text(
                          'Nunca compartas tus códigos de acceso con nadie.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
