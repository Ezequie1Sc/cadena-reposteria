import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme/app_durations.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_theme_extensions.dart';

enum AppToastType { success, error, warning, info }

abstract final class AppToast {
  static final _visible = Expando<({String key, bool persistent})>();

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
    if (current?.key == key || (current?.persistent == true && !persistent)) {
      return;
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (icon, accent) = switch (type) {
      AppToastType.success => (LucideIcons.checkCircle2, context.dulce.success),
      AppToastType.error => (LucideIcons.alertCircle, colors.error),
      AppToastType.warning => (
          LucideIcons.alertTriangle,
          context.dulce.warning
        ),
      AppToastType.info => (LucideIcons.info, context.dulce.info),
    };
    final notification = (key: key, persistent: persistent);
    _visible[messenger] = notification;
    messenger.removeCurrentSnackBar();
    final controller = messenger.showSnackBar(
      SnackBar(
        key: ValueKey(key),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        padding: const EdgeInsetsDirectional.only(start: 12),
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.borderXl,
          side: BorderSide(color: context.dulce.border),
        ),
        backgroundColor: colors.surface,
        duration: duration,
        persist: persistent,
        showCloseIcon: persistent,
        closeIconColor: colors.onSurfaceVariant,
        actionOverflowThreshold: 0.27,
        action: actionLabel != null && onAction != null
            ? SnackBarAction(
                label: actionLabel,
                textColor: colors.primary,
                onPressed: onAction,
              )
            : null,
        content: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(0, 8, 12, 8),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, color: accent, size: 17),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.onSurface,
                        ),
                      ),
                      if (message.isNotEmpty)
                        Text(
                          message,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      snackBarAnimationStyle: MediaQuery.disableAnimationsOf(context)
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

abstract final class AppSnackBar {
  static void show(BuildContext context, String title, String message) {
    AppToast.info(context, title, message);
  }
}
