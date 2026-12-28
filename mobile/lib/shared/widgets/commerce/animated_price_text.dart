import 'package:flutter/material.dart';

import '../../../app/theme/v5_design_system.dart';
import '../../../core/utils/money.dart';
import 'app_commerce_widgets.dart';

/// [PriceText] que interpola el importe cuando cambia (cantidades, tarifas o
/// descuentos). Con movimiento reducido muestra el valor final de inmediato.
class AnimatedPriceText extends StatelessWidget {
  const AnimatedPriceText({
    super.key,
    required this.money,
    this.style,
    this.currencyStyle,
    this.prefix = '',
    this.textAlign,
  });

  final Money money;
  final TextStyle? style;
  final TextStyle? currencyStyle;
  final String prefix;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final target = money.centavos.toDouble();
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: target),
      duration: V5Motion.resolve(context, const Duration(milliseconds: 280)),
      curve: V5Motion.emphasized,
      builder: (_, value, __) => PriceText(
        money: Money.fromCentavos(value.round()),
        style: style,
        currencyStyle: currencyStyle,
        prefix: prefix,
        textAlign: textAlign,
      ),
    );
  }
}
