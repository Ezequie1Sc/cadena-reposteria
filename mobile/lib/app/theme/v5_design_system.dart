import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  /// Fondo crema del contenido del Home (modo claro).
  static const Color homeCream = Color(0xFFFAF6EF);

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

  static Color success(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? successDark
          : successLight;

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
  /// AnimatedSize no admite duración cero: con movimiento reducido usa 1 ms.
  static Duration atLeastFrame(Duration value) =>
      value > Duration.zero ? value : const Duration(milliseconds: 1);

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
/// Estado visual de un campo V5.
enum V5FieldStatus { neutral, focused, valid, invalid }

/// Campo de texto V5 con cuatro estados (neutro, enfoque, válido, inválido).
///
/// Los errores no se muestran de forma prematura: el campo se valida al
/// perder el foco por primera vez (o al enviar el formulario) y a partir de
/// entonces se revalida en vivo. Con [validateOnChange] la validación en vivo
/// empieza en cuanto el texto alcanza [liveMinLength] caracteres.
class V5TextField extends StatelessWidget {
  const V5TextField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    this.prefixIcon,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.validator,
    this.onSubmitted,
    this.enabled = true,
    this.showLabel = true,
    this.dense = false,
    this.showValidState = true,
    this.inputFormatters,
  });

  /// Restricciones de entrada opcionales (longitud, mayúsculas, dígitos).
  final List<TextInputFormatter>? inputFormatters;

  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData? prefixIcon;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;

  /// Si es `false`, la etiqueta solo se expone a accesibilidad.
  final bool showLabel;

  /// Variante compacta (menor altura interna).
  final bool dense;

  /// Muestra el borde verde cuando el valor es válido.
  final bool showValidState;

  @override
  Widget build(BuildContext context) {
    return _V5InputField(
      controller: controller,
      label: label,
      hint: hint,
      prefixIcon: prefixIcon,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      autofillHints: autofillHints,
      validator: validator,
      onSubmitted: onSubmitted,
      enabled: enabled,
      showLabel: showLabel,
      dense: dense,
      showValidState: showValidState,
      inputFormatters: inputFormatters,
      obscurable: false,
    );
  }
}

/// Campo de contraseña V5 con alternancia de visibilidad propia.
class V5PasswordField extends StatelessWidget {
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
    this.showValidState = true,
    this.validateOnChange = false,
    this.liveMinLength = 1,
    this.showValidIcon = false,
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

  /// Muestra el borde verde cuando el valor es válido.
  final bool showValidState;

  /// Valida en tiempo real (p. ej. confirmación de contraseña).
  final bool validateOnChange;

  /// Longitud desde la que empieza la validación en tiempo real.
  final int liveMinLength;

  /// Muestra un check cuando el valor es válido.
  final bool showValidIcon;

  @override
  Widget build(BuildContext context) {
    return _V5InputField(
      controller: controller,
      label: label,
      hint: hint,
      prefixIcon: LucideIcons.lock,
      keyboardType: TextInputType.visiblePassword,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      validator: validator,
      onSubmitted: onSubmitted,
      enabled: enabled,
      showLabel: showLabel,
      dense: dense,
      showValidState: showValidState,
      validateOnChange: validateOnChange,
      liveMinLength: liveMinLength,
      showValidIcon: showValidIcon,
      obscurable: true,
    );
  }
}

class _V5InputField extends StatefulWidget {
  const _V5InputField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.obscurable,
    this.prefixIcon,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.validator,
    this.onSubmitted,
    this.enabled = true,
    this.showLabel = true,
    this.dense = false,
    this.showValidState = true,
    this.validateOnChange = false,
    this.liveMinLength = 1,
    this.showValidIcon = false,
    this.inputFormatters,
  });

  final List<TextInputFormatter>? inputFormatters;
  final TextEditingController controller;
  final String label;
  final String hint;
  final bool obscurable;
  final IconData? prefixIcon;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final bool showLabel;
  final bool dense;
  final bool showValidState;
  final bool validateOnChange;
  final int liveMinLength;
  final bool showValidIcon;

  @override
  State<_V5InputField> createState() => _V5InputFieldState();
}

class _V5InputFieldState extends State<_V5InputField> {
  static const _transition = Duration(milliseconds: 220);

  final _focusNode = FocusNode();
  final _fieldKey = GlobalKey<FormFieldState<String>>();
  bool _focused = false;
  bool _obscure = true;

  /// El usuario ya interactuó lo suficiente para recibir retroalimentación.
  bool _engaged = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
    widget.controller.addListener(_onTextChange);
  }

  @override
  void didUpdateWidget(covariant _V5InputField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChange);
      widget.controller.addListener(_onTextChange);
    }
  }

  void _onFocusChange() {
    final focused = _focusNode.hasFocus;
    if (_focused == focused) return;
    setState(() {
      _focused = focused;
      // Al salir del campo con contenido, se activa la retroalimentación.
      if (!focused && widget.controller.text.isNotEmpty) _engaged = true;
    });
  }

  void _onTextChange() {
    final text = widget.controller.text;
    final live = widget.validateOnChange &&
        text.isNotEmpty &&
        text.length >= widget.liveMinLength;
    if (live && !_engaged) {
      setState(() => _engaged = true);
    } else if (_engaged && text.isEmpty && widget.validateOnChange) {
      // Campo vaciado: vuelve a neutro sin mostrar error.
      setState(() => _engaged = false);
    } else {
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChange);
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  V5FieldStatus _status() {
    final text = widget.controller.text;
    final hasError = _fieldKey.currentState?.hasError ?? false;
    final error = widget.validator?.call(text);
    if ((_engaged && error != null) || (hasError && error != null)) {
      return V5FieldStatus.invalid;
    }
    if (_focused) {
      return widget.showValidState &&
              _engaged &&
              text.isNotEmpty &&
              error == null
          ? V5FieldStatus.valid
          : V5FieldStatus.focused;
    }
    if (widget.showValidState && _engaged && text.isNotEmpty && error == null) {
      return V5FieldStatus.valid;
    }
    return V5FieldStatus.neutral;
  }

  @override
  Widget build(BuildContext context) {
    final textPrimary = V5Colors.textPrimary(context);
    final textMuted = V5Colors.textMuted(context);
    final fill = V5Colors.inputFill(context);
    final neutral = V5Colors.border(context);
    final errorColor = V5Colors.error(context);
    final successColor = V5Colors.success(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final focusColor = isDark ? const Color(0xFFE5A3AE) : V5Colors.burgundy;
    final reduceMotion = V5Motion.reduceMotion(context);
    final duration = reduceMotion ? Duration.zero : _transition;

    final status = _status();
    final accent = switch (status) {
      V5FieldStatus.neutral => neutral,
      V5FieldStatus.focused => focusColor,
      V5FieldStatus.valid => successColor,
      V5FieldStatus.invalid => errorColor,
    };
    final borderWidth = status == V5FieldStatus.neutral ? 1.0 : 1.5;
    final iconColor = status == V5FieldStatus.neutral ? textMuted : accent;

    OutlineInputBorder outline(Color color, double width) => OutlineInputBorder(
          borderRadius: V5Radius.borderInput,
          borderSide: BorderSide(color: color, width: width),
        );

    Widget? suffix;
    final validIcon = widget.showValidIcon && status == V5FieldStatus.valid;
    if (widget.obscurable || validIcon) {
      suffix = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSwitcher(
            duration: duration,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: ScaleTransition(scale: anim, child: child),
            ),
            child: validIcon
                ? Icon(
                    LucideIcons.circleCheck,
                    key: const ValueKey('valid'),
                    size: 18,
                    color: successColor,
                    semanticLabel: 'Coincide',
                  )
                : const SizedBox.shrink(key: ValueKey('none')),
          ),
          if (widget.obscurable)
            IconButton(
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
                  color: _focused ? focusColor : textMuted,
                ),
              ),
            )
          else
            const SizedBox(width: V5Spacing.md),
        ],
      );
    }

    final field = TextFormField(
      key: _fieldKey,
      controller: widget.controller,
      focusNode: _focusNode,
      enabled: widget.enabled,
      obscureText: widget.obscurable && _obscure,
      enableSuggestions: !widget.obscurable,
      autocorrect: !widget.obscurable,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      textCapitalization: widget.textCapitalization,
      autofillHints: widget.autofillHints,
      inputFormatters: widget.inputFormatters,
      validator: widget.validator,
      autovalidateMode:
          _engaged ? AutovalidateMode.always : AutovalidateMode.disabled,
      onFieldSubmitted: widget.onSubmitted,
      style: V5Typography.body.copyWith(color: textPrimary),
      cursorColor: focusColor,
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
            ? Icon(widget.prefixIcon, size: 19, color: iconColor)
            : null,
        suffixIcon: suffix,
        border: outline(neutral, 1),
        enabledBorder: outline(accent, borderWidth),
        focusedBorder: outline(accent, 1.6),
        errorBorder: outline(errorColor, 1.5),
        focusedErrorBorder: outline(errorColor, 1.6),
        errorStyle: V5Typography.caption.copyWith(color: errorColor),
        errorMaxLines: 2,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showLabel) ...[
          AnimatedDefaultTextStyle(
            duration: duration,
            style: V5Typography.fieldLabel.copyWith(
              color: _focused ? focusColor : textPrimary,
            ),
            child: Text(widget.label),
          ),
          const SizedBox(height: V5Spacing.sm),
        ],
        // Halo sutil del color del estado, con transición de 220 ms.
        AnimatedContainer(
          duration: duration,
          curve: V5Motion.standard,
          decoration: BoxDecoration(
            borderRadius: V5Radius.borderInput,
            boxShadow: [
              BoxShadow(
                color: accent.withValues(
                  alpha: status == V5FieldStatus.focused ||
                          status == V5FieldStatus.valid
                      ? 0.16
                      : 0,
                ),
                blurRadius: 10,
                spreadRadius: 0.5,
              ),
            ],
          ),
          child: Semantics(
            label: widget.showLabel ? null : widget.label,
            child: field,
          ),
        ),
      ],
    );
  }
}
