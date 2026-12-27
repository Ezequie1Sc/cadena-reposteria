import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/constants/app_assets.dart';
import 'app_colors.dart';

/// Tokens visuales V5.0 para el rediseño comercial premium de DulceGestión.
/// Se mantienen aislados para no alterar pantallas fuera de la Fase 1.
abstract final class V5Colors {
  static const Color burgundy = AppColors.burgundy; // #6D0D1A
  static const Color burgundyPressed = Color(0xFF560A14);
  static const Color burgundyDeep = Color(0xFF470710);

  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);

  // Superficies claras neutras
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightInputFill = Color(0xFFF4F4F6);
  static const Color lightBorder = Color(0xFFE4E4E9);
  static const Color lightDivider = Color(0xFFEBEBF0);
  static const Color lightTextPrimary = Color(0xFF141416);
  static const Color lightTextSecondary = Color(0xFF636369);
  static const Color lightTextMuted = Color(0xFF8E8E95);

  // Superficies oscuras neutras
  static const Color darkSurface = Color(0xFF121214);
  static const Color darkInputFill = Color(0xFF1E1E22);
  static const Color darkBorder = Color(0xFF2E2E35);
  static const Color darkDivider = Color(0xFF28282E);
  static const Color darkTextPrimary = Color(0xFFF6F6F8);
  static const Color darkTextSecondary = Color(0xFFA7A7B0);
  static const Color darkTextMuted = Color(0xFF7B7B85);

  // Semánticos accesibles
  static const Color errorLight = Color(0xFFC62828);
  static const Color errorDark = Color(0xFFF87171);
  static const Color successLight = Color(0xFF15803D);
  static const Color successDark = Color(0xFF4ADE80);
  static const Color warningLight = Color(0xFFB45309);
  static const Color warningDark = Color(0xFFFBBF24);

  static Color surface(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSurface
          : lightSurface;

  static Color inputFill(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkInputFill
          : lightInputFill;

  static Color border(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkBorder
          : lightBorder;

  static Color divider(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkDivider
          : lightDivider;

  static Color textPrimary(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkTextPrimary
          : lightTextPrimary;

  static Color textSecondary(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkTextSecondary
          : lightTextSecondary;

  static Color textMuted(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkTextMuted
          : lightTextMuted;

  static Color error(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? errorDark : errorLight;
}

abstract final class V5Spacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
}

abstract final class V5Radius {
  static const double input = 14;
  static const double sheet = 28;
  static const double pill = 999;

  static const BorderRadius borderInput =
      BorderRadius.all(Radius.circular(input));
  static const BorderRadius borderSheetTop =
      BorderRadius.vertical(top: Radius.circular(sheet));
  static const BorderRadius borderPill =
      BorderRadius.all(Radius.circular(pill));
}

abstract final class V5Typography {
  static const String fontFamily = 'Inter';

  static const TextStyle displayHero = TextStyle(
    fontFamily: fontFamily,
    fontSize: 32,
    fontWeight: FontWeight.w700,
    height: 1.12,
    letterSpacing: -0.65,
  );

  static const TextStyle screenTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 26,
    fontWeight: FontWeight.w700,
    height: 1.18,
    letterSpacing: -0.45,
  );

  static const TextStyle subtitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.45,
    letterSpacing: -0.1,
  );

  static const TextStyle fieldLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    height: 1.3,
    letterSpacing: 0.05,
  );

  static const TextStyle buttonLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: 0.05,
  );

  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.35,
  );
}

abstract final class V5Motion {
  static const Duration press = Duration(milliseconds: 110);
  static const Duration fast = Duration(milliseconds: 180);
  static const Duration medium = Duration(milliseconds: 300);
  static const Duration page = Duration(milliseconds: 420);
  static const Duration splashTotal = Duration(milliseconds: 1750);

  static const Curve decelerate = Cubic(0.16, 1.0, 0.3, 1.0);
  static const Curve standard = Curves.easeInOutCubic;
  static const Curve emphasized = Curves.easeOutCubic;

  static bool reduceMotion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  static Duration resolve(BuildContext context, Duration base) =>
      reduceMotion(context) ? Duration.zero : base;
}

/// Renderiza el wordmark SVG original de DulceGestión con color configurable.
class V5Wordmark extends StatelessWidget {
  const V5Wordmark({
    super.key,
    this.width,
    this.height,
    this.color = V5Colors.white,
    this.semanticsLabel = 'DulceGestión',
  });

  final double? width;
  final double? height;
  final Color color;
  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      AppAssets.logoWordmark,
      width: width,
      height: height,
      fit: BoxFit.contain,
      semanticsLabel: semanticsLabel,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}

/// Microinteracción táctil sutil de escala al presionar.
class V5Pressable extends StatefulWidget {
  const V5Pressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.978,
  });

  final Widget child;
  final bool enabled;
  final double pressedScale;

  @override
  State<V5Pressable> createState() => _V5PressableState();
}

class _V5PressableState extends State<V5Pressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!widget.enabled || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = V5Motion.reduceMotion(context);
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: (_pressed && !reduceMotion) ? widget.pressedScale : 1.0,
        duration: reduceMotion ? Duration.zero : V5Motion.press,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Botón primario pill borgoña (#6D0D1A) con texto blanco y estado de carga.
class V5PrimaryButton extends StatelessWidget {
  const V5PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final effectiveOnPressed = isLoading ? null : onPressed;
    return V5Pressable(
      enabled: effectiveOnPressed != null,
      child: SizedBox(
        width: double.infinity,
        height: 54,
        child: FilledButton(
          onPressed: effectiveOnPressed,
          style: FilledButton.styleFrom(
            backgroundColor: V5Colors.burgundy,
            foregroundColor: V5Colors.white,
            disabledBackgroundColor: V5Colors.burgundy.withValues(alpha: 0.65),
            disabledForegroundColor: V5Colors.white.withValues(alpha: 0.85),
            shape: const RoundedRectangleBorder(
              borderRadius: V5Radius.borderPill,
            ),
            elevation: 0,
            textStyle: V5Typography.buttonLabel,
          ),
          child: AnimatedSwitcher(
            duration: V5Motion.resolve(context, V5Motion.fast),
            child: isLoading
                ? const SizedBox(
                    key: ValueKey('v5-primary-loading'),
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: V5Colors.white,
                    ),
                  )
                : Text(
                    label,
                    key: ValueKey('v5-primary-$label'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
          ),
        ),
      ),
    );
  }
}

/// Campo de texto minimalista V5 con etiqueta visible y foco animado suave.
class V5TextField extends StatefulWidget {
  const V5TextField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    this.prefixIcon,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.validator,
    this.onSubmitted,
    this.enabled = true,
    this.showLabel = true,
    this.dense = false,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData? prefixIcon;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;

  /// Si es `false`, la etiqueta solo se expone a accesibilidad.
  final bool showLabel;

  /// Variante compacta (menor altura interna).
  final bool dense;

  @override
  State<V5TextField> createState() => _V5TextFieldState();
}

class _V5TextFieldState extends State<V5TextField> {
  final _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (_focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textPrimary = V5Colors.textPrimary(context);
    final textMuted = V5Colors.textMuted(context);
    final fill = V5Colors.inputFill(context);
    final border = V5Colors.border(context);
    final errorColor = V5Colors.error(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showLabel) ...[
          AnimatedDefaultTextStyle(
            duration: V5Motion.resolve(context, V5Motion.fast),
            style: V5Typography.fieldLabel.copyWith(
              color: _focused ? V5Colors.burgundy : textPrimary,
            ),
            child: Text(widget.label),
          ),
          const SizedBox(height: V5Spacing.sm),
        ],
        Semantics(
          label: widget.showLabel ? null : widget.label,
          child: TextFormField(
            controller: widget.controller,
            focusNode: _focusNode,
            enabled: widget.enabled,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            autofillHints: widget.autofillHints,
            validator: widget.validator,
            onFieldSubmitted: widget.onSubmitted,
            style: V5Typography.body.copyWith(color: textPrimary),
            cursorColor: V5Colors.burgundy,
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: V5Typography.body.copyWith(color: textMuted),
              filled: true,
              fillColor: fill,
              contentPadding: EdgeInsets.symmetric(
                horizontal: V5Spacing.lg,
                vertical: widget.dense ? 13 : 16,
              ),
              prefixIcon: widget.prefixIcon != null
                  ? Icon(
                      widget.prefixIcon,
                      size: 19,
                      color: _focused ? V5Colors.burgundy : textMuted,
                    )
                  : null,
              border: OutlineInputBorder(
                borderRadius: V5Radius.borderInput,
                borderSide: BorderSide(color: border, width: 1),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: V5Radius.borderInput,
                borderSide: BorderSide(color: border, width: 1),
              ),
              focusedBorder: const OutlineInputBorder(
                borderRadius: V5Radius.borderInput,
                borderSide: BorderSide(color: V5Colors.burgundy, width: 1.6),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: V5Radius.borderInput,
                borderSide: BorderSide(color: errorColor, width: 1.2),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: V5Radius.borderInput,
                borderSide: BorderSide(color: errorColor, width: 1.6),
              ),
              errorStyle: V5Typography.caption.copyWith(color: errorColor),
            ),
          ),
        ),
      ],
    );
  }
}

/// Campo de contraseña minimalista V5 con alternancia suave de visibilidad.
class V5PasswordField extends StatefulWidget {
  const V5PasswordField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    this.textInputAction,
    this.autofillHints,
    this.validator,
    this.onSubmitted,
    this.enabled = true,
    this.showLabel = true,
    this.dense = false,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;

  /// Si es `false`, la etiqueta solo se expone a accesibilidad.
  final bool showLabel;

  /// Variante compacta (menor altura interna).
  final bool dense;

  @override
  State<V5PasswordField> createState() => _V5PasswordFieldState();
}

class _V5PasswordFieldState extends State<V5PasswordField> {
  final _focusNode = FocusNode();
  bool _focused = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (_focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textPrimary = V5Colors.textPrimary(context);
    final textMuted = V5Colors.textMuted(context);
    final fill = V5Colors.inputFill(context);
    final border = V5Colors.border(context);
    final errorColor = V5Colors.error(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showLabel) ...[
          AnimatedDefaultTextStyle(
            duration: V5Motion.resolve(context, V5Motion.fast),
            style: V5Typography.fieldLabel.copyWith(
              color: _focused ? V5Colors.burgundy : textPrimary,
            ),
            child: Text(widget.label),
          ),
          const SizedBox(height: V5Spacing.sm),
        ],
        Semantics(
          label: widget.showLabel ? null : widget.label,
          child: TextFormField(
            controller: widget.controller,
            focusNode: _focusNode,
            enabled: widget.enabled,
            obscureText: _obscure,
            textInputAction: widget.textInputAction,
            autofillHints: widget.autofillHints,
            validator: widget.validator,
            onFieldSubmitted: widget.onSubmitted,
            style: V5Typography.body.copyWith(color: textPrimary),
            cursorColor: V5Colors.burgundy,
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: V5Typography.body.copyWith(color: textMuted),
              filled: true,
              fillColor: fill,
              contentPadding: EdgeInsets.symmetric(
                horizontal: V5Spacing.lg,
                vertical: widget.dense ? 13 : 16,
              ),
              prefixIcon: Icon(
                LucideIcons.lock,
                size: 19,
                color: _focused ? V5Colors.burgundy : textMuted,
              ),
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Mostrar contraseña' : 'Ocultar contraseña',
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: AnimatedSwitcher(
                  duration: V5Motion.resolve(context, V5Motion.fast),
                  transitionBuilder: (child, anim) =>
                      FadeTransition(opacity: anim, child: child),
                  child: Icon(
                    _obscure ? LucideIcons.eye : LucideIcons.eyeOff,
                    key: ValueKey(_obscure),
                    size: 19,
                    color: _focused ? V5Colors.burgundy : textMuted,
                  ),
                ),
              ),
              border: OutlineInputBorder(
                borderRadius: V5Radius.borderInput,
                borderSide: BorderSide(color: border, width: 1),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: V5Radius.borderInput,
                borderSide: BorderSide(color: border, width: 1),
              ),
              focusedBorder: const OutlineInputBorder(
                borderRadius: V5Radius.borderInput,
                borderSide: BorderSide(color: V5Colors.burgundy, width: 1.6),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: V5Radius.borderInput,
                borderSide: BorderSide(color: errorColor, width: 1.2),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: V5Radius.borderInput,
                borderSide: BorderSide(color: errorColor, width: 1.6),
              ),
              errorStyle: V5Typography.caption.copyWith(color: errorColor),
            ),
          ),
        ),
      ],
    );
  }
}
