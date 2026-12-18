import 'package:flutter/widgets.dart';

/// Duraciones centralizadas de animación. Respetan accesibilidad de movimiento reducido.
abstract final class AppDurations {
  static const Duration micro = Duration(milliseconds: 160);
  static const Duration component = Duration(milliseconds: 220);
  static const Duration screen = Duration(milliseconds: 280);
  static const Duration splashFade = Duration(milliseconds: 350);
  static const Duration confirmation = Duration(milliseconds: 450);
  static const Duration toastAutoDismiss = Duration(seconds: 4);
  static const Duration searchDebounce = Duration(milliseconds: 350);

  static Duration resolve(BuildContext context, Duration base) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return reduceMotion ? Duration.zero : base;
  }
}
