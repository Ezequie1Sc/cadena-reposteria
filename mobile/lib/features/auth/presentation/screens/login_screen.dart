import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../widgets/google_sign_in_button.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  late final AnimationController _animController;
  late final Animation<double> _headerFade;
  late final Animation<Offset> _headerSlide;
  late final Animation<double> _sheetFade;
  late final Animation<Offset> _sheetSlide;

  bool _submitting = false;
  bool _googleSubmitting = false;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..forward();

    _headerFade = CurvedAnimation(
      parent: _animController,
      curve: const Interval(0.0, 0.55, curve: Curves.easeOut),
    );
    _headerSlide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.0, 0.60, curve: V5Motion.decelerate),
      ),
    );
    _sheetFade = CurvedAnimation(
      parent: _animController,
      curve: const Interval(0.18, 0.85, curve: Curves.easeOut),
    );
    _sheetSlide = Tween<Offset>(
      begin: const Offset(0, 0.04),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.18, 0.90, curve: V5Motion.decelerate),
      ),
    );
  }

  @override
  void dispose() {
    _animController.dispose();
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

  void _handleBack() {
    if (context.canPop()) context.pop();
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
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduceMotion = V5Motion.reduceMotion(context);
    final surface = V5Colors.surface(context);
    final textSecondary = V5Colors.textSecondary(context);
    final dividerColor = V5Colors.divider(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: surface,
        systemNavigationBarIconBrightness:
            isDark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: V5Colors.burgundy,
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Encabezado borgoña limpio con botón de regreso y logotipo.
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            V5Spacing.lg,
                            V5Spacing.sm,
                            V5Spacing.xxl,
                            V5Spacing.xxl,
                          ),
                          // Padding (no ConstrainedBox) para que IntrinsicHeight
                          // mida el encabezado con el mismo ancho del layout.
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: math.max(
                                0,
                                (constraints.maxWidth -
                                        V5Spacing.lg -
                                        V5Spacing.xxl -
                                        480) /
                                    2,
                              ),
                            ),
                            child: Center(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      if (Navigator.canPop(context))
                                        IconButton(
                                          onPressed: _handleBack,
                                          tooltip: 'Regresar',
                                          icon: const Icon(
                                            LucideIcons.arrowLeft,
                                            color: V5Colors.white,
                                            size: 22,
                                          ),
                                          style: IconButton.styleFrom(
                                            minimumSize: const Size(44, 44),
                                            backgroundColor: V5Colors.white
                                                .withValues(alpha: 0.12),
                                            shape: const CircleBorder(),
                                          ),
                                        ),
                                      const Spacer(),
                                      const Hero(
                                        tag: 'dg-v5-wordmark',
                                        child: V5Wordmark(
                                          height: 28,
                                          color: V5Colors.white,
                                        ),
                                      ),
                                      const Spacer(),
                                      const SizedBox(width: 44),
                                    ],
                                  ),
                                  const SizedBox(height: V5Spacing.xl),
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      left: V5Spacing.sm,
                                    ),
                                    child: FadeTransition(
                                      opacity: reduceMotion
                                          ? const AlwaysStoppedAnimation(1.0)
                                          : _headerFade,
                                      child: SlideTransition(
                                        position: reduceMotion
                                            ? const AlwaysStoppedAnimation(
                                                Offset.zero,
                                              )
                                            : _headerSlide,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Bienvenido de nuevo',
                                              style: V5Typography.screenTitle
                                                  .copyWith(
                                                color: V5Colors.white,
                                              ),
                                            ),
                                            const SizedBox(
                                              height: V5Spacing.xs,
                                            ),
                                            Text(
                                              'Tus momentos dulces te esperan.',
                                              style: V5Typography.subtitle
                                                  .copyWith(
                                                color: V5Colors.white
                                                    .withValues(alpha: 0.80),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        // Panel principal con esquinas superiores redondeadas.
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: surface,
                              borderRadius: V5Radius.borderSheetTop,
                            ),
                            child: SafeArea(
                              top: false,
                              child: Center(
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 480),
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      V5Spacing.xxl,
                                      V5Spacing.xxxl - 4,
                                      V5Spacing.xxl,
                                      V5Spacing.xxl,
                                    ),
                                    child: FadeTransition(
                                      opacity: reduceMotion
                                          ? const AlwaysStoppedAnimation(1.0)
                                          : _sheetFade,
                                      child: SlideTransition(
                                        position: reduceMotion
                                            ? const AlwaysStoppedAnimation(
                                                Offset.zero,
                                              )
                                            : _sheetSlide,
                                        child: Form(
                                          key: _formKey,
                                          child: AutofillGroup(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                V5TextField(
                                                  controller: _emailCtrl,
                                                  label: 'Correo electrónico',
                                                  hint: 'correo@ejemplo.com',
                                                  prefixIcon: LucideIcons.mail,
                                                  keyboardType: TextInputType
                                                      .emailAddress,
                                                  textInputAction:
                                                      TextInputAction.next,
                                                  autofillHints: const [
                                                    AutofillHints.email,
                                                  ],
                                                  validator:
                                                      AppValidators.email,
                                                ),
                                                const SizedBox(
                                                  height: V5Spacing.lg + 2,
                                                ),
                                                V5PasswordField(
                                                  controller: _passwordCtrl,
                                                  label: 'Contraseña',
                                                  hint: 'Ingresa tu contraseña',
                                                  textInputAction:
                                                      TextInputAction.done,
                                                  autofillHints: const [
                                                    AutofillHints.password,
                                                  ],
                                                  validator: AppValidators
                                                      .loginPassword,
                                                  onSubmitted: (_) => _submit(),
                                                ),
                                                const SizedBox(
                                                  height: V5Spacing.xs,
                                                ),
                                                Align(
                                                  alignment:
                                                      Alignment.centerRight,
                                                  child: TextButton(
                                                    onPressed: () =>
                                                        context.push(
                                                      AppRoutes.forgotPassword,
                                                    ),
                                                    style: TextButton.styleFrom(
                                                      foregroundColor: isDark
                                                          ? V5Colors.white
                                                          : V5Colors.burgundy,
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal:
                                                            V5Spacing.xs,
                                                        vertical: V5Spacing.sm,
                                                      ),
                                                      textStyle: V5Typography
                                                          .caption
                                                          .copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                    child: const Text(
                                                      '¿Olvidaste tu contraseña?',
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(
                                                  height: V5Spacing.md,
                                                ),
                                                V5PrimaryButton(
                                                  label: 'Iniciar sesión',
                                                  isLoading: _submitting,
                                                  onPressed: _googleSubmitting
                                                      ? null
                                                      : _submit,
                                                ),
                                                if (!AppConfig.isStaging) ...[
                                                  const SizedBox(
                                                    height: V5Spacing.xl,
                                                  ),
                                                  Row(
                                                    children: [
                                                      Expanded(
                                                        child: Divider(
                                                          color: dividerColor,
                                                          height: 1,
                                                        ),
                                                      ),
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal:
                                                              V5Spacing.md,
                                                        ),
                                                        child: Text(
                                                          'o continúa con',
                                                          style: V5Typography
                                                              .caption
                                                              .copyWith(
                                                            color:
                                                                textSecondary,
                                                          ),
                                                        ),
                                                      ),
                                                      Expanded(
                                                        child: Divider(
                                                          color: dividerColor,
                                                          height: 1,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(
                                                    height: V5Spacing.xl,
                                                  ),
                                                  V5Pressable(
                                                    enabled: !_submitting &&
                                                        !_googleSubmitting,
                                                    child: GoogleSignInButton(
                                                      isLoading:
                                                          _googleSubmitting,
                                                      onPressed: _submitting
                                                          ? null
                                                          : _handleGoogleSignIn,
                                                    ),
                                                  ),
                                                ],
                                                const Spacer(),
                                                const SizedBox(
                                                  height: V5Spacing.xxl,
                                                ),
                                                Center(
                                                  child: SizedBox(
                                                    height: 48,
                                                    child: TextButton(
                                                      onPressed: _submitting ||
                                                              _googleSubmitting
                                                          ? null
                                                          : _handleGuestNotice,
                                                      style:
                                                          TextButton.styleFrom(
                                                        foregroundColor: isDark
                                                            ? V5Colors.white
                                                            : V5Colors.burgundy,
                                                      ),
                                                      child: const Text(
                                                        'Explorar como invitado',
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                Center(
                                                  child: GestureDetector(
                                                    behavior:
                                                        HitTestBehavior.opaque,
                                                    onTap: () =>
                                                        context.pushReplacement(
                                                      AppRoutes.register,
                                                    ),
                                                    child: Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        vertical: V5Spacing.sm,
                                                        horizontal:
                                                            V5Spacing.md,
                                                      ),
                                                      child: Text.rich(
                                                        TextSpan(
                                                          text:
                                                              '¿No tienes cuenta? ',
                                                          style: V5Typography
                                                              .caption
                                                              .copyWith(
                                                            color:
                                                                textSecondary,
                                                          ),
                                                          children: [
                                                            TextSpan(
                                                              text:
                                                                  'Regístrate',
                                                              style:
                                                                  V5Typography
                                                                      .caption
                                                                      .copyWith(
                                                                color: isDark
                                                                    ? V5Colors
                                                                        .white
                                                                    : V5Colors
                                                                        .burgundy,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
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
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
