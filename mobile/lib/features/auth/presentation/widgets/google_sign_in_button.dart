import 'package:flutter/material.dart';

import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/inputs/app_inputs.dart';

/// Botón oficial "Continuar con Google" con emblema multicolor oficial de Google.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({
    super.key,
    required this.onPressed,
    this.isLoading = false,
    this.label = 'Continuar con Google',
    this.forceLight = false,
    this.compact = false,
  });

  final VoidCallback? onPressed;
  final bool isLoading;
  final String label;
  final bool forceLight;

  /// Variante compacta: solo el emblema oficial, con [label] como tooltip y
  /// etiqueta de accesibilidad.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = !forceLight && theme.brightness == Brightness.dark;
    final backgroundColor = isDark ? const Color(0xFF1F1A1B) : Colors.white;
    final borderColor = isDark
        ? context.dulce.border
        : (forceLight ? Colors.transparent : const Color(0xFFDADCE0));
    final foregroundColor =
        isDark ? theme.colorScheme.onSurface : const Color(0xFF1F1F1F);

    if (compact) {
      return Tooltip(
        message: label,
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: SizedBox.square(
            dimension: 56,
            child: OutlinedButton(
              key: const ValueKey('google-signin-button'),
              onPressed: isLoading ? null : onPressed,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.square(56),
                padding: EdgeInsets.zero,
                backgroundColor: backgroundColor,
                disabledBackgroundColor:
                    backgroundColor.withValues(alpha: 0.72),
                side: BorderSide(color: borderColor, width: 1.2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: isLoading
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: theme.colorScheme.primary,
                      ),
                    )
                  : const SizedBox(
                      width: 24,
                      height: 24,
                      child: CustomPaint(painter: _GoogleGLogoPainter()),
                    ),
            ),
          ),
        ),
      );
    }

    return OutlinedButton(
      key: const ValueKey('google-signin-button'),
      onPressed: isLoading ? null : onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        disabledBackgroundColor: backgroundColor.withValues(alpha: 0.72),
        side: BorderSide(color: borderColor, width: 1.2),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.borderPill),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      ),
      child: isLoading
          ? SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: theme.colorScheme.primary,
              ),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CustomPaint(painter: _GoogleGLogoPainter()),
                ),
                const SizedBox(width: AppSpacing.md),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: foregroundColor,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.1,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Emblema multicolor "G" de Google conforme a la identidad oficial.
class _GoogleGLogoPainter extends CustomPainter {
  const _GoogleGLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / 24.0;
    final scaleY = size.height / 24.0;
    canvas.save();
    canvas.scale(scaleX, scaleY);

    // Azul (#4285F4)
    final blue = Path()
      ..moveTo(23.49, 12.27)
      ..cubicTo(23.49, 11.48, 23.42, 10.73, 23.3, 10.0)
      ..lineTo(12.0, 10.0)
      ..lineTo(12.0, 14.51)
      ..lineTo(18.47, 14.51)
      ..cubicTo(18.18, 15.99, 17.34, 17.25, 16.08, 18.1)
      ..lineTo(16.08, 21.12)
      ..lineTo(19.93, 21.12)
      ..cubicTo(22.19, 19.04, 23.49, 15.94, 23.49, 12.27)
      ..close();
    canvas.drawPath(blue, Paint()..color = const Color(0xFF4285F4));

    // Verde (#34A853)
    final green = Path()
      ..moveTo(12.0, 24.0)
      ..cubicTo(15.24, 24.0, 17.95, 22.92, 19.93, 21.12)
      ..lineTo(16.08, 18.1)
      ..cubicTo(15.01, 18.82, 13.62, 19.25, 12.0, 19.25)
      ..cubicTo(8.87, 19.25, 6.22, 17.14, 5.28, 14.29)
      ..lineTo(1.31, 14.29)
      ..lineTo(1.31, 17.38)
      ..cubicTo(3.29, 21.31, 7.31, 24.0, 12.0, 24.0)
      ..close();
    canvas.drawPath(green, Paint()..color = const Color(0xFF34A853));

    // Amarillo (#FBBC05)
    final yellow = Path()
      ..moveTo(5.28, 14.29)
      ..cubicTo(5.04, 13.57, 4.9, 12.8, 4.9, 12.0)
      ..cubicTo(4.9, 11.2, 5.04, 10.43, 5.28, 9.71)
      ..lineTo(5.28, 6.62)
      ..lineTo(1.31, 6.62)
      ..cubicTo(0.48, 8.24, 0.0, 10.06, 0.0, 12.0)
      ..cubicTo(0.0, 13.94, 0.48, 15.76, 1.31, 17.38)
      ..lineTo(5.28, 14.29)
      ..close();
    canvas.drawPath(yellow, Paint()..color = const Color(0xFFFBBC05));

    // Rojo (#EA4335)
    final red = Path()
      ..moveTo(12.0, 4.75)
      ..cubicTo(13.77, 4.75, 15.35, 5.36, 16.6, 6.55)
      ..lineTo(20.02, 3.13)
      ..cubicTo(17.95, 1.19, 15.24, 0.0, 12.0, 0.0)
      ..cubicTo(7.31, 0.0, 3.29, 2.69, 1.31, 6.62)
      ..lineTo(5.28, 9.71)
      ..cubicTo(6.22, 6.86, 8.87, 4.75, 12.0, 4.75)
      ..close();
    canvas.drawPath(red, Paint()..color = const Color(0xFFEA4335));

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Modal explícito de vinculación de cuenta tras respuesta HTTP 409 en `POST /auth/google`.
class GoogleAccountLinkDialog {
  static Future<({String email, String password})?> show({
    required BuildContext context,
    String? suggestedEmail,
    required String serverMessage,
  }) {
    return AppBottomSheet.show<({String email, String password})>(
      context: context,
      title: 'Vincular cuenta con Google',
      child: _LinkForm(suggestedEmail: suggestedEmail, message: serverMessage),
    );
  }
}

class _LinkForm extends StatefulWidget {
  const _LinkForm({this.suggestedEmail, required this.message});
  final String? suggestedEmail;
  final String message;
  @override
  State<_LinkForm> createState() => _LinkFormState();
}

class _LinkFormState extends State<_LinkForm> {
  final formKey = GlobalKey<FormState>();
  late final emailCtrl = TextEditingController(text: widget.suggestedEmail);
  final passwordCtrl = TextEditingController();
  bool submitted = false;
  @override
  void dispose() {
    emailCtrl.dispose();
    passwordCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: context.dulce.textSecondary,
                  ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Confirma tu correo y contraseña actual de DulceGestión para vincular tu cuenta de Google de forma segura.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppTextField(
              controller: emailCtrl,
              label: 'Correo electrónico',
              hint: 'correo@ejemplo.com',
              keyboardType: TextInputType.emailAddress,
              validator: AppValidators.email,
            ),
            const SizedBox(height: AppSpacing.md),
            AppPasswordField(
              controller: passwordCtrl,
              label: 'Contraseña actual',
              hint: 'Ingresa tu contraseña',
              validator: AppValidators.loginPassword,
            ),
            const SizedBox(height: AppSpacing.xl),
            AppPrimaryButton(
              label: 'Confirmar y vincular',
              onPressed: () {
                if (submitted || !(formKey.currentState?.validate() ?? false)) {
                  return;
                }
                submitted = true;
                Navigator.of(context).pop(
                  (
                    email: emailCtrl.text.trim(),
                    password: passwordCtrl.text,
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      );
}
