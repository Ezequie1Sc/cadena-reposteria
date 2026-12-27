import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme/app_durations.dart';
import '../../../app/theme/v5_design_system.dart';

/// Tipos de notificación interna. [removal] se usa para favoritos y
/// eliminaciones (borgoña de marca).
enum AppToastType { success, error, warning, info, removal }

/// Notificación interna V5: cápsula compacta, centrada y ajustada al
/// contenido, que se muestra sobre la barra de navegación flotante.
abstract final class AppToast {
  static final _visible = Expando<({String key, bool persistent})>();

  static const Color successColor = Color(0xFF37845A);
  static const Color removalColor = V5Colors.burgundy;
  static const Color warningColor = Color(0xFFC98A1E);
  static const Color errorColor = Color(0xFFD0454C);
  static const Color infoColor = Color(0xFF857575);

  static void show(
    BuildContext context, {
    required AppToastType type,
    required String title,
    String message = '',
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 2),
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final persistent =
        type == AppToastType.error || type == AppToastType.warning;
    final key = '${type.name}|$title|$message|$actionLabel';
    final current = _visible[messenger];
    // Evita acumular notificaciones iguales y no tapa errores pendientes.
    if (current?.key == key || (current?.persistent == true && !persistent)) {
      return;
    }

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final notification = (key: key, persistent: persistent);
    _visible[messenger] = notification;
    messenger.removeCurrentSnackBar();
    final controller = messenger.showSnackBar(
      SnackBar(
        key: ValueKey(key),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        padding: EdgeInsets.zero,
        elevation: 0,
        backgroundColor: Colors.transparent,
        duration: duration,
        persist: persistent,
        content: _ToastCapsule(
          type: type,
          title: title,
          message: message,
          actionLabel: onAction == null ? null : actionLabel,
          onAction: onAction == null
              ? null
              : () {
                  messenger.hideCurrentSnackBar(
                    reason: SnackBarClosedReason.action,
                  );
                  onAction();
                },
          onClose: persistent
              ? () => messenger.hideCurrentSnackBar(
                    reason: SnackBarClosedReason.dismiss,
                  )
              : null,
          reduceMotion: reduceMotion,
        ),
      ),
      snackBarAnimationStyle: reduceMotion
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: AppDurations.component,
              reverseDuration: AppDurations.micro,
            ),
    );
    unawaited(
      controller.closed.then((_) {
        if (identical(_visible[messenger], notification)) {
          _visible[messenger] = null;
        }
      }),
    );
  }

  static void success(
    BuildContext context,
    String title, [
    String message = '',
  ]) =>
      show(context, type: AppToastType.success, title: title, message: message);

  static void error(BuildContext context, String title, String message) =>
      show(context, type: AppToastType.error, title: title, message: message);

  static void warning(BuildContext context, String title, String message) =>
      show(context, type: AppToastType.warning, title: title, message: message);

  static void info(BuildContext context, String title, String message) =>
      show(context, type: AppToastType.info, title: title, message: message);
}

class _ToastCapsule extends StatelessWidget {
  const _ToastCapsule({
    required this.type,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    required this.onClose,
    required this.reduceMotion,
  });

  final AppToastType type;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onClose;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final (icon, accent) = switch (type) {
      AppToastType.success => (LucideIcons.check, AppToast.successColor),
      AppToastType.removal => (LucideIcons.trash2, AppToast.removalColor),
      AppToastType.warning => (
          LucideIcons.triangleAlert,
          AppToast.warningColor
        ),
      AppToastType.error => (LucideIcons.x, AppToast.errorColor),
      AppToastType.info => (LucideIcons.info, AppToast.infoColor),
    };
    final surface = dark ? const Color(0xFF2A2326) : V5Colors.white;
    final textColor =
        dark ? V5Colors.darkTextPrimary : V5Colors.lightTextPrimary;
    final secondary =
        dark ? V5Colors.darkTextSecondary : V5Colors.lightTextSecondary;
    final actionColor = dark ? const Color(0xFFF3A9B4) : V5Colors.burgundy;

    final Widget iconDisc = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Icon(icon, color: Colors.white, size: 16),
    );

    final capsule = DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: dark ? V5Colors.darkBorder : const Color(0xFFEDE8E9),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.40 : 0.12),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 46, maxWidth: 420),
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            9,
            7,
            onClose != null || actionLabel != null ? 6 : 18,
            7,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              reduceMotion
                  ? iconDisc
                  : TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.6, end: 1),
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutBack,
                      builder: (_, v, child) =>
                          Transform.scale(scale: v, child: child),
                      child: iconDisc,
                    ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: textColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (message.isNotEmpty)
                      Text(
                        message,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: secondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (actionLabel != null)
                TextButton(
                  onPressed: onAction,
                  style: TextButton.styleFrom(
                    foregroundColor: actionColor,
                    minimumSize: const Size(48, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    textStyle: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(actionLabel!),
                ),
              if (onClose != null)
                IconButton(
                  onPressed: onClose,
                  tooltip: 'Cerrar',
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  color: secondary,
                  icon: const Icon(LucideIcons.x),
                ),
            ],
          ),
        ),
      ),
    );

    final centered = Center(child: capsule);
    if (reduceMotion) return centered;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - v)),
          child: child,
        ),
      ),
      child: centered,
    );
  }
}

abstract final class AppSnackBar {
  static void show(BuildContext context, String title, String message) {
    AppToast.info(context, title, message);
  }
}
