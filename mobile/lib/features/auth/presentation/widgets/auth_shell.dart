import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/constants/app_assets.dart';

enum AuthShellMode { login, register }

/// Lienzo compartido de Login y Register.
///
/// Ambas rutas usan la misma página y la misma [sharedKey], de modo que al
/// navegar entre ellas el estado del lienzo se conserva y la interfaz se
/// transforma: logotipo y mascota interpolan posición y escala, el panel
/// blanco anima su altura y los formularios se funden con un leve
/// desplazamiento.
class AuthShell extends StatefulWidget {
  const AuthShell({
    super.key,
    required this.mode,
    required this.child,
  });

  /// Clave global que mantiene vivo el lienzo entre Login y Register.
  static final GlobalKey<State<AuthShell>> sharedKey =
      GlobalKey<State<AuthShell>>(debugLabel: 'auth-shell');

  final AuthShellMode mode;

  /// Contenido del formulario; debe llevar una clave distinta por modo.
  final Widget child;

  static const Duration morphDuration = Duration(milliseconds: 420);
  static const double panelRadius = 32;

  @override
  State<AuthShell> createState() => _AuthShellState();
}

class _AuthShellState extends State<AuthShell> with TickerProviderStateMixin {
  late final AnimationController _morph = AnimationController(
    vsync: this,
    duration: AuthShell.morphDuration,
    value: _target(widget.mode),
  );
  late final CurvedAnimation _morphCurve = CurvedAnimation(
    parent: _morph,
    curve: V5Motion.standard,
  );
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );
  late final CurvedAnimation _entranceCurve = CurvedAnimation(
    parent: _entrance,
    curve: V5Motion.decelerate,
  );

  static double _target(AuthShellMode mode) =>
      mode == AuthShellMode.register ? 1 : 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entrance.status == AnimationStatus.dismissed) {
      if (V5Motion.reduceMotion(context)) {
        _entrance.value = 1;
      } else {
        _entrance.forward();
      }
    }
  }

  @override
  void didUpdateWidget(covariant AuthShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode == widget.mode) return;
    final target = _target(widget.mode);
    if (V5Motion.reduceMotion(context)) {
      _morph.value = target;
    } else {
      _morph.animateTo(target);
    }
  }

  @override
  void dispose() {
    _morphCurve.dispose();
    _entranceCurve.dispose();
    _morph.dispose();
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduceMotion = V5Motion.reduceMotion(context);
    final surface = V5Colors.surface(context);
    final media = MediaQuery.of(context);
    // Se usa la altura de pantalla (no la del cuerpo) para que el teclado no
    // encoja la mascota ni el logotipo.
    final screenHeight = media.size.height;
    final topInset = media.padding.top;
    final mascotBase = (screenHeight * 0.2).clamp(112.0, 168.0);
    final switchDuration =
        reduceMotion ? Duration.zero : AuthShell.morphDuration;

    final switcher = AnimatedSwitcher(
      duration: switchDuration,
      reverseDuration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
      switchInCurve: const Interval(0.25, 1, curve: V5Motion.decelerate),
      switchOutCurve: Curves.easeIn,
      // Mismo árbol para el formulario entrante y el saliente: el saliente
      // conserva su estado mientras se desvanece.
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, if (current != null) current],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.035),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: widget.child,
    );
    // Con reducción de movimiento se omite AnimatedSize: con duración cero
    // reprograma su propio layout.
    final form = reduceMotion
        ? switcher
        : AnimatedSize(
            duration: AuthShell.morphDuration,
            curve: V5Motion.standard,
            alignment: Alignment.topCenter,
            child: switcher,
          );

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
        body: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
              child: AnimatedBuilder(
                animation: Listenable.merge([_morphCurve, _entranceCurve]),
                child: form,
                builder: (context, form) {
                  final t = _morphCurve.value;
                  final enter = _entranceCurve.value;
                  final logoHeight = lerpDouble(34, 28, t)!;
                  final logoTop = topInset + lerpDouble(36, 22, t)!;
                  final gap = lerpDouble(16, 10, t)!;
                  final mascotSize = mascotBase * lerpDouble(1, 0.74, t)!;
                  final mascotTop = logoTop + logoHeight + gap;
                  // El 14 % inferior de la mascota (sus manos) descansa
                  // sobre el panel.
                  final headerHeight = mascotTop + mascotSize * 0.86;
                  final overlap = mascotSize * 0.14;
                  final panelMinHeight = (constraints.maxHeight - headerHeight)
                      .clamp(0.0, double.infinity);
                  final panelShift = (1 - enter) * 28;

                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(height: headerHeight),
                          Transform.translate(
                            offset: Offset(0, panelShift),
                            child: Container(
                              constraints: BoxConstraints(
                                minHeight: panelMinHeight + panelShift,
                              ),
                              decoration: BoxDecoration(
                                color: surface,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(AuthShell.panelRadius),
                                ),
                              ),
                              child: SafeArea(
                                top: false,
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 480),
                                    child: Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        V5Spacing.xxl,
                                        overlap + V5Spacing.md,
                                        V5Spacing.xxl,
                                        V5Spacing.xxl,
                                      ),
                                      child: Opacity(
                                        opacity: enter,
                                        child: form,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Positioned(
                        top: logoTop,
                        left: 0,
                        right: 0,
                        height: logoHeight,
                        child: Opacity(
                          opacity: enter,
                          child: const Center(
                            child: V5Wordmark(color: V5Colors.white),
                          ),
                        ),
                      ),
                      Positioned(
                        top: mascotTop + panelShift,
                        left: 0,
                        right: 0,
                        height: mascotSize,
                        child: Center(
                          child: Opacity(
                            opacity: enter,
                            child: Image.asset(
                              AppAssets.chefAuth,
                              width: mascotSize,
                              height: mascotSize,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.medium,
                              gaplessPlayback: true,
                              excludeFromSemantics: true,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Título centrado del panel de autenticación.
class AuthPanelTitle extends StatelessWidget {
  const AuthPanelTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: V5Typography.screenTitle.copyWith(
        color: V5Colors.textPrimary(context),
      ),
    );
  }
}

/// Texto entre dos líneas divisorias sutiles («Iniciar sesión con»).
class AuthDividerLabel extends StatelessWidget {
  const AuthDividerLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final color = V5Colors.divider(context);
    return Row(
      children: [
        Expanded(child: Divider(color: color, thickness: 1, height: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: V5Spacing.md),
          child: Text(
            text,
            style: V5Typography.caption.copyWith(
              color: V5Colors.textMuted(context),
            ),
          ),
        ),
        Expanded(child: Divider(color: color, thickness: 1, height: 1)),
      ],
    );
  }
}

/// Enlace inferior «¿No tienes cuenta? Regístrate» / «¿Ya tienes cuenta? …».
class AuthFooterLink extends StatelessWidget {
  const AuthFooterLink({
    super.key,
    required this.prompt,
    required this.action,
    required this.onTap,
  });

  final String prompt;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: V5Radius.borderPill,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: V5Spacing.md,
              horizontal: V5Spacing.md,
            ),
            child: Text.rich(
              TextSpan(
                text: '$prompt ',
                style: V5Typography.caption.copyWith(
                  color: V5Colors.textSecondary(context),
                ),
                children: [
                  TextSpan(
                    text: action,
                    style: V5Typography.caption.copyWith(
                      color: isDark ? V5Colors.white : V5Colors.burgundy,
                      fontWeight: FontWeight.w600,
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
