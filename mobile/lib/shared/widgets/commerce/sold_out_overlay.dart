import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/v5_design_system.dart';

/// Capa «AGOTADO» para fotografías de producto: oscurecimiento uniforme del
/// 20 % y un sello diagonal rojo centrado, rotado −12°. Se dibuja por completo
/// con widgets y se adapta al tamaño de su contenedor.
///
/// Debe usarse solo cuando el inventario de la sucursal es cero; nunca para
/// estados de carga o error.
class SoldOutOverlay extends StatelessWidget {
  const SoldOutOverlay({super.key, required this.visible});

  static const Color stampColor = Color(0xFFB91C24);
  static const double _angle = -12 * math.pi / 180;

  final bool visible;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: V5Motion.resolve(context, const Duration(milliseconds: 200)),
        curve: Curves.easeOut,
        child: LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth.isFinite ? box.maxWidth : 200.0;
            final stampWidth = width * 0.68;
            return Semantics(
              label: visible ? 'Producto agotado' : null,
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.20),
                child: Center(
                  child: Transform.rotate(
                    angle: _angle,
                    child: Container(
                      width: stampWidth,
                      padding: EdgeInsets.symmetric(
                        horizontal: stampWidth * 0.08,
                        vertical: stampWidth * 0.045,
                      ),
                      decoration: BoxDecoration(
                        color: stampColor,
                        borderRadius: BorderRadius.circular(
                          math.max(3, stampWidth * 0.025),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.18),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'AGOTADO',
                          maxLines: 1,
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 40,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
