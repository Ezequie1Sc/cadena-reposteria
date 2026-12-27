import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/theme/v5_design_system.dart';

/// Nivel de fortaleza estimado (solo informativo).
enum PasswordStrength { veryWeak, weak, good, strong }

/// Estimación local de fortaleza: nunca envía la contraseña fuera del
/// dispositivo. Combina entropía aproximada por longitud y variedad de
/// caracteres con penalizaciones por patrones predecibles.
abstract final class PasswordStrengthEstimator {
  static const _sequences = [
    'abcdefghijklmnopqrstuvwxyz',
    '0123456789',
    'qwertyuiop',
    'asdfghjkl',
    'zxcvbnm',
  ];

  static const _commonWords = [
    'password',
    'contraseña',
    'contrasena',
    'qwerty',
    'admin',
    'iloveyou',
    'letmein',
    'welcome',
    'bienvenido',
    'dulcegestion',
    'pastel',
    'teamo',
  ];

  /// Puntuación aproximada en bits.
  static double bits(String password, {List<String> context = const []}) {
    if (password.isEmpty) return 0;
    final lower = password.toLowerCase();
    var pool = 0;
    if (RegExp('[a-zñ]').hasMatch(password)) pool += 27;
    if (RegExp('[A-ZÑ]').hasMatch(password)) pool += 27;
    if (RegExp(r'\d').hasMatch(password)) pool += 10;
    if (RegExp(r'[^a-zA-ZñÑ\d]').hasMatch(password)) pool += 33;
    var score = password.length * (math.log(math.max(pool, 1)) / math.ln2);

    // Poca variedad de caracteres.
    final unique = lower.split('').toSet().length;
    if (unique <= 2) score *= 0.2;
    if (unique < password.length / 2) score *= 0.75;

    // Repeticiones (aaa, 111) y secuencias (abcd, 1234, qwer).
    if (RegExp(r'(.)\1{2,}').hasMatch(lower)) score *= 0.8;
    if (_hasSequence(lower)) score *= 0.7;

    // Palabras comunes, años y datos personales.
    if (_commonWords.any(lower.contains)) score *= 0.5;
    if (RegExp(r'(19|20)\d{2}').hasMatch(lower)) score *= 0.85;
    for (final raw in context) {
      final token = raw.trim().toLowerCase();
      if (token.length >= 3 && lower.contains(token)) score *= 0.5;
    }
    return score;
  }

  static PasswordStrength estimate(
    String password, {
    int minLength = 8,
    List<String> context = const [],
  }) {
    final b = bits(password, context: context);
    PasswordStrength level;
    if (b < 35) {
      level = PasswordStrength.veryWeak;
    } else if (b < 50) {
      level = PasswordStrength.weak;
    } else if (b < 70) {
      level = PasswordStrength.good;
    } else {
      level = PasswordStrength.strong;
    }
    // Por debajo de la longitud mínima nunca se muestra como buena.
    if (password.length < minLength && level.index > 1) {
      level = PasswordStrength.weak;
    }
    return level;
  }

  static bool _hasSequence(String value) {
    for (final seq in _sequences) {
      for (var i = 0; i + 4 <= seq.length; i++) {
        final chunk = seq.substring(i, i + 4);
        if (value.contains(chunk) ||
            value.contains(chunk.split('').reversed.join())) {
          return true;
        }
      }
    }
    return false;
  }
}

/// Indicador de cuatro segmentos animados. Aparece al comenzar a escribir y
/// no bloquea el envío: la validación real la hace el formulario.
class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({
    super.key,
    required this.controller,
    this.minLength = 8,
    this.context = const [],
  });

  final TextEditingController controller;
  final int minLength;

  /// Datos personales (nombre, correo) que no deberían formar la contraseña.
  final List<TextEditingController> context;

  static const _labels = ['Muy débil', 'Débil', 'Buena', 'Muy segura'];
  static const _colors = [
    Color(0xFFDC2626), // rojo
    Color(0xFFF97316), // naranja
    Color(0xFFEAB308), // amarillo
    Color(0xFF16A34A), // verde
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, ...this.context]),
      builder: (context, _) {
        final text = controller.text;
        final visible = text.isNotEmpty;
        final level = PasswordStrengthEstimator.estimate(
          text,
          minLength: minLength,
          context: [for (final c in this.context) ...c.text.split('@')],
        );
        final reduceMotion = V5Motion.reduceMotion(context);
        final duration = V5Motion.resolve(context, V5Motion.medium);
        final color = _colors[level.index];
        final track = V5Colors.divider(context);

        final content = !visible
            ? const SizedBox(width: double.infinity)
            : Semantics(
                liveRegion: true,
                label: 'Seguridad de contraseña: ${_labels[level.index]}',
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.only(top: V5Spacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          for (var i = 0; i < 4; i++) ...[
                            if (i > 0) const SizedBox(width: 6),
                            Expanded(
                              child: AnimatedContainer(
                                duration: duration,
                                curve: V5Motion.standard,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: i <= level.index ? color : track,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Seguridad de contraseña',
                              style: V5Typography.caption.copyWith(
                                color: V5Colors.textMuted(context),
                              ),
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: duration,
                            child: Text(
                              _labels[level.index],
                              key: ValueKey(level),
                              style: V5Typography.caption.copyWith(
                                color: color,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
        // Con reducción de movimiento se omite AnimatedSize (duración cero).
        if (reduceMotion) return content;
        return AnimatedSize(
          duration: duration,
          curve: V5Motion.standard,
          alignment: Alignment.topCenter,
          child: content,
        );
      },
    );
  }
}
