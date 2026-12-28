import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_config.dart';

/// Identificación visual discreta para Staging Sandbox (QA y demo normal).
/// Nunca se renderiza en Production.
class StagingEnvironmentBanner extends StatelessWidget {
  const StagingEnvironmentBanner({
    super.key,
    this.isFinancialFlow = false,
    this.compact = false,
  });

  final bool isFinancialFlow;

  /// Una sola línea discreta, siempre visible, para pantallas de pago V5.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (!AppConfig.usesSandboxBackend) return const SizedBox.shrink();
    if (compact) {
      return Semantics(
        container: true,
        label: 'Demostración Sandbox. Ambiente de pruebas: usa solo tarjetas '
            'de prueba autorizadas por Mercado Pago. No se realizan cobros reales.',
        child: ExcludeSemantics(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF6D0D1A).withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.flaskConical,
                  size: 13,
                  color: Color(0xFF6D0D1A),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    isFinancialFlow
                        ? 'Sandbox · Solo tarjetas de prueba, sin cobros reales'
                        : 'Demostración · Ambiente de pruebas',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: const Color(0xFF6D0D1A),
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF4E6D8),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFF6D0D1A).withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            LucideIcons.flaskConical,
            size: 16,
            color: Color(0xFF6D0D1A),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isFinancialFlow ? 'DEMOSTRACIÓN · SANDBOX' : 'DEMOSTRACIÓN',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF6D0D1A),
                        letterSpacing: 0.6,
                      ),
                ),
                if (isFinancialFlow) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Ambiente de pruebas. Utiliza únicamente tarjetas de prueba autorizadas por Mercado Pago.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: const Color(0xFF6D0D1A),
                        ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
