import 'package:flutter/material.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme_extensions.dart';

/// Lenguaje visual centralizado del Skeleton Shimmer de DulceGestión V5.0.
abstract final class V5Skeleton {
  static const Color base = Color(0xFFD6CEC6);
  static const Color mid = Color(0xFFE3DBD3);
  static const Color highlight = Color(0xFFFFFDF9);
  static const Duration cycle = Duration(milliseconds: 1250);
}

/// Reloj único del shimmer. Todas las cajas comparten un controlador y la onda
/// se calcula en coordenadas de pantalla, de modo que avanza sincronizada a
/// través de toda la vista. El controlador solo corre mientras existe al menos
/// un skeleton montado y se detiene con movimiento reducido.
class V5ShimmerScope extends StatefulWidget {
  const V5ShimmerScope({super.key, required this.child});
  final Widget child;

  static _V5ShimmerScopeState? _maybeOf(BuildContext context) {
    final element =
        context.getElementForInheritedWidgetOfExactType<_ShimmerInherited>();
    return (element?.widget as _ShimmerInherited?)?.state;
  }

  @override
  State<V5ShimmerScope> createState() => _V5ShimmerScopeState();
}

class _V5ShimmerScopeState extends State<V5ShimmerScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller =
      AnimationController(vsync: this, duration: V5Skeleton.cycle);
  int _clients = 0;
  bool _reduceMotion = false;

  bool get reduceMotion => _reduceMotion;

  void attach() {
    _clients++;
    _sync();
  }

  void detach() {
    _clients--;
    _sync();
  }

  void _sync() {
    if (_clients > 0 && !_reduceMotion) {
      if (!controller.isAnimating) controller.repeat();
    } else if (controller.isAnimating) {
      controller.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _sync();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _ShimmerInherited(state: this, child: widget.child);
}

class _ShimmerInherited extends InheritedWidget {
  const _ShimmerInherited({required this.state, required super.child});
  final _V5ShimmerScopeState state;

  @override
  bool updateShouldNotify(_ShimmerInherited old) => old.state != state;
}

/// Bloque de carga con onda luminosa horizontal. Conserva sus dimensiones para
/// que el contenido real ocupe el mismo espacio al llegar.
class ShimmerBox extends StatefulWidget {
  const ShimmerBox({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = AppRadius.borderMd,
  });

  final double width;
  final double height;
  final BorderRadius borderRadius;

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin {
  _V5ShimmerScopeState? _scope;

  /// Solo sin [V5ShimmerScope] (pruebas aisladas): reloj propio.
  AnimationController? _local;

  Animation<double> get _clock => _scope?.controller ?? _local!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = V5ShimmerScope._maybeOf(context);
    if (scope != _scope) {
      _scope?.detach();
      _scope = scope?..attach();
    }
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_scope == null) {
      _local ??= AnimationController(vsync: this, duration: V5Skeleton.cycle);
      if (reduce) {
        _local!.stop();
      } else if (!_local!.isAnimating) {
        _local!.repeat();
      }
    }
  }

  @override
  void dispose() {
    _scope?.detach();
    _local?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ext = context.dulce;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return RepaintBoundary(
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: CustomPaint(
          painter: _ShimmerPainter(
            box: context,
            clock: _clock,
            radius: widget.borderRadius,
            animate: !reduce,
            base: dark ? ext.skeletonBase : V5Skeleton.base,
            mid: dark ? ext.skeletonHighlight : V5Skeleton.mid,
            highlight: dark
                ? Color.lerp(ext.skeletonHighlight, Colors.white, 0.18)!
                : V5Skeleton.highlight,
          ),
        ),
      ),
    );
  }
}

class _ShimmerPainter extends CustomPainter {
  _ShimmerPainter({
    required this.box,
    required this.clock,
    required this.radius,
    required this.animate,
    required this.base,
    required this.mid,
    required this.highlight,
  }) : super(repaint: animate ? clock : null);

  final BuildContext box;
  final Animation<double> clock;
  final BorderRadius radius;
  final bool animate;
  final Color base;
  final Color mid;
  final Color highlight;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = radius.toRRect(Offset.zero & size);
    final paint = Paint()..color = base;
    final render = box.findRenderObject();
    if (animate && render is RenderBox && render.attached) {
      // Onda en coordenadas de pantalla: todas las cajas comparten la fase.
      final screen = MediaQuery.maybeSizeOf(box)?.width ?? 400;
      final dx = render.localToGlobal(Offset.zero).dx;
      final band = screen * 0.7;
      final left = -band + clock.value * (screen + band * 2) - dx;
      paint.shader = LinearGradient(
        colors: [base, mid, highlight, mid, base],
        stops: const [0, 0.3, 0.5, 0.7, 1],
      ).createShader(Rect.fromLTWH(left, 0, band, size.height));
    }
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_ShimmerPainter old) =>
      old.base != base ||
      old.mid != mid ||
      old.highlight != highlight ||
      old.radius != radius ||
      old.animate != animate ||
      old.clock != clock;
}

/// Línea de texto simulada.
class SkeletonLine extends StatelessWidget {
  const SkeletonLine({super.key, required this.width, this.height = 12});
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => ShimmerBox(
        width: width,
        height: height,
        borderRadius: AppRadius.borderPill,
      );
}

/// Tarjeta blanca contenedora de un skeleton (misma superficie que la real).
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.radius = 20,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: child,
      );
}

class ProductSkeleton extends StatelessWidget {
  const ProductSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: AppRadius.borderLg,
        border: Border.all(color: context.dulce.border),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShimmerBox(
            width: double.infinity,
            height: 120,
            borderRadius: AppRadius.borderMd,
          ),
          SizedBox(height: AppSpacing.sm),
          ShimmerBox(width: 110, height: 14),
          SizedBox(height: AppSpacing.xs),
          ShimmerBox(width: 70, height: 16),
        ],
      ),
    );
  }
}

class CatalogSkeleton extends StatelessWidget {
  const CatalogSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: AppSpacing.md,
        mainAxisSpacing: AppSpacing.md,
        mainAxisExtent: 190,
      ),
      itemCount: 4,
      itemBuilder: (_, __) => const ProductSkeleton(),
    );
  }
}

class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShimmerBox(
            width: double.infinity,
            height: 140,
            borderRadius: AppRadius.borderXl,
          ),
          SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              ShimmerBox(
                width: 72,
                height: 34,
                borderRadius: AppRadius.borderPill,
              ),
              SizedBox(width: AppSpacing.sm),
              ShimmerBox(
                width: 88,
                height: 34,
                borderRadius: AppRadius.borderPill,
              ),
              SizedBox(width: AppSpacing.sm),
              ShimmerBox(
                width: 82,
                height: 34,
                borderRadius: AppRadius.borderPill,
              ),
            ],
          ),
          SizedBox(height: AppSpacing.xl),
          CatalogSkeleton(),
        ],
      ),
    );
  }
}

class OrderSkeleton extends StatelessWidget {
  const OrderSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.lg),
      itemCount: 4,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (_, __) => const ShimmerBox(
        width: double.infinity,
        height: 112,
        borderRadius: AppRadius.borderLg,
      ),
    );
  }
}

class ProfileSkeleton extends StatelessWidget {
  const ProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          ShimmerBox(
            width: double.infinity,
            height: 96,
            borderRadius: AppRadius.borderXl,
          ),
          SizedBox(height: AppSpacing.lg),
          ShimmerBox(
            width: double.infinity,
            height: 56,
            borderRadius: AppRadius.borderLg,
          ),
          SizedBox(height: AppSpacing.sm),
          ShimmerBox(
            width: double.infinity,
            height: 56,
            borderRadius: AppRadius.borderLg,
          ),
        ],
      ),
    );
  }
}

class AppLoadingIndicator extends StatelessWidget {
  const AppLoadingIndicator({super.key, this.size = 24});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: size,
        height: size,
        child: CircularProgressIndicator(
          strokeWidth: 2.4,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class AppLoadingOverlay extends StatelessWidget {
  const AppLoadingOverlay({
    super.key,
    required this.isLoading,
    required this.child,
    this.message,
  });

  final bool isLoading;
  final Widget child;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        if (isLoading)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.35),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: AppRadius.borderLg,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const AppLoadingIndicator(),
                      if (message != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          message!,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Skeletons específicos V5.0: cada uno replica la estructura de su pantalla.
// ---------------------------------------------------------------------------

/// Tarjeta de producto (Home, Catálogo, Favoritos): foto 4:5 con radio 18,
/// nombre en dos líneas, categoría y precio.
class ProductCardSkeleton extends StatelessWidget {
  const ProductCardSkeleton({super.key});

  static const double imageAspect = 4 / 5;
  static const double textBlockHeight = 92;

  @override
  Widget build(BuildContext context) => const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: imageAspect,
            child: ShimmerBox(
              width: double.infinity,
              height: double.infinity,
              borderRadius: BorderRadius.all(Radius.circular(18)),
            ),
          ),
          SizedBox(height: 10),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonLine(width: double.infinity, height: 13),
                SizedBox(height: 6),
                SkeletonLine(width: 90, height: 13),
                SizedBox(height: 8),
                SkeletonLine(width: 64, height: 10),
                SizedBox(height: 8),
                SkeletonLine(width: 78, height: 15),
              ],
            ),
          ),
        ],
      );
}

/// Rejilla de productos con las mismas columnas, espacios y alto de celda que
/// la rejilla real, para que el contenido no salte al llegar.
class ProductGridSkeleton extends StatelessWidget {
  const ProductGridSkeleton({
    super.key,
    required this.columns,
    this.crossSpacing = AppSpacing.md,
    this.mainSpacing = AppSpacing.md + 2,
    this.count = 4,
  });

  final int columns;
  final double crossSpacing;
  final double mainSpacing;
  final int count;

  @override
  Widget build(BuildContext context) {
    final scale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final cell =
            (constraints.maxWidth - crossSpacing * (columns - 1)) / columns;
        return GridView.builder(
          key: const ValueKey('product-grid-skeleton'),
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: crossSpacing,
            mainAxisSpacing: mainSpacing,
            mainAxisExtent: cell / ProductCardSkeleton.imageAspect +
                ProductCardSkeleton.textBlockHeight * scale,
          ),
          itemCount: count < columns ? columns : count,
          itemBuilder: (_, __) => const ProductCardSkeleton(),
        );
      },
    );
  }
}

/// Categoría fotográfica circular con su etiqueta.
class CategoryItemSkeleton extends StatelessWidget {
  const CategoryItemSkeleton({super.key, this.size = 68});
  final double size;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ShimmerBox(
            width: size,
            height: size,
            borderRadius: const BorderRadius.all(Radius.circular(999)),
          ),
          const SizedBox(height: 10),
          SkeletonLine(width: size * 0.7, height: 10),
        ],
      );
}

/// Detalle de producto: fotografía grande, panel crema superpuesto con
/// nombre, categoría, precio, descripción y barra de compra.
class ProductDetailSkeleton extends StatelessWidget {
  const ProductDetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final imageHeight =
        (media.size.width * 0.95).clamp(240.0, media.size.height * 0.52);
    return Stack(
      key: const ValueKey('product-detail-skeleton'),
      children: [
        ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            ShimmerBox(
              width: double.infinity,
              height: imageHeight,
              borderRadius: BorderRadius.zero,
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonLine(width: 220, height: 22),
                  SizedBox(height: 10),
                  SkeletonLine(width: 110, height: 12),
                  SizedBox(height: AppSpacing.lg),
                  SkeletonLine(width: 120, height: 26),
                  SizedBox(height: AppSpacing.lg),
                  SkeletonLine(width: double.infinity),
                  SizedBox(height: 8),
                  SkeletonLine(width: double.infinity),
                  SizedBox(height: 8),
                  SkeletonLine(width: 180),
                  SizedBox(height: AppSpacing.xl),
                  SkeletonLine(width: 150, height: 16),
                  SizedBox(height: AppSpacing.md),
                ],
              ),
            ),
            const RecommendationsSkeleton(),
          ],
        ),
        Positioned(
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          bottom: media.padding.bottom + AppSpacing.md,
          child: const Row(
            children: [
              ShimmerBox(
                width: 120,
                height: 52,
                borderRadius: AppRadius.borderPill,
              ),
              SizedBox(width: AppSpacing.md),
              Expanded(
                child: ShimmerBox(
                  width: double.infinity,
                  height: 52,
                  borderRadius: AppRadius.borderPill,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Carril horizontal de recomendaciones (tarjeta cuadrada + textos).
class RecommendationsSkeleton extends StatelessWidget {
  const RecommendationsSkeleton({super.key, this.cardWidth = 132});
  final double cardWidth;

  @override
  Widget build(BuildContext context) {
    final scale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.0);
    return SizedBox(
      key: const ValueKey('recommendations-skeleton'),
      height: cardWidth + 74 * scale,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        itemCount: 4,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.md),
        itemBuilder: (_, __) => SizedBox(
          width: cardWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShimmerBox(
                width: cardWidth,
                height: cardWidth,
                borderRadius: const BorderRadius.all(Radius.circular(16)),
              ),
              const SizedBox(height: 8),
              SkeletonLine(width: cardWidth * 0.85),
              const SizedBox(height: 6),
              const SkeletonLine(width: 60, height: 13),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lista de direcciones: icono de tipo, alias, dos líneas y selector.
class AddressListSkeleton extends StatelessWidget {
  const AddressListSkeleton({super.key, this.count = 3});
  final int count;

  @override
  Widget build(BuildContext context) => ListView.separated(
        key: const ValueKey('address-list-skeleton'),
        padding: const EdgeInsets.all(AppSpacing.lg),
        physics: const NeverScrollableScrollPhysics(),
        itemCount: count,
        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
        itemBuilder: (_, __) => const SkeletonCard(
          child: Row(
            children: [
              ShimmerBox(
                width: 44,
                height: 44,
                borderRadius: BorderRadius.all(Radius.circular(14)),
              ),
              SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonLine(width: 90, height: 14),
                    SizedBox(height: 8),
                    SkeletonLine(width: double.infinity),
                    SizedBox(height: 6),
                    SkeletonLine(width: 160, height: 11),
                  ],
                ),
              ),
              SizedBox(width: AppSpacing.md),
              ShimmerBox(
                width: 22,
                height: 22,
                borderRadius: BorderRadius.all(Radius.circular(999)),
              ),
            ],
          ),
        ),
      );
}

/// Sucursales: nombre, dirección, horario y acción.
class BranchListSkeleton extends StatelessWidget {
  const BranchListSkeleton({super.key, this.count = 3});
  final int count;

  @override
  Widget build(BuildContext context) => ListView.separated(
        key: const ValueKey('branch-list-skeleton'),
        padding: const EdgeInsets.all(AppSpacing.lg),
        physics: const NeverScrollableScrollPhysics(),
        itemCount: count,
        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
        itemBuilder: (_, __) => const SkeletonCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ShimmerBox(
                    width: 40,
                    height: 40,
                    borderRadius: BorderRadius.all(Radius.circular(999)),
                  ),
                  SizedBox(width: AppSpacing.md),
                  Expanded(child: SkeletonLine(width: 150, height: 15)),
                ],
              ),
              SizedBox(height: AppSpacing.md),
              SkeletonLine(width: double.infinity),
              SizedBox(height: 6),
              SkeletonLine(width: 200, height: 11),
              SizedBox(height: AppSpacing.md),
              ShimmerBox(
                width: double.infinity,
                height: 44,
                borderRadius: AppRadius.borderPill,
              ),
            ],
          ),
        ),
      );
}

/// Sesiones activas (Seguridad): icono de dispositivo y dos líneas.
class SessionListSkeleton extends StatelessWidget {
  const SessionListSkeleton({super.key, this.count = 2});
  final int count;

  @override
  Widget build(BuildContext context) => Column(
        key: const ValueKey('session-list-skeleton'),
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.sm),
            const Row(
              children: [
                ShimmerBox(
                  width: 40,
                  height: 40,
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonLine(width: 140, height: 13),
                      SizedBox(height: 6),
                      SkeletonLine(width: 190, height: 11),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      );
}

/// Transferencia SPEI: importe, estado y filas de datos bancarios copiables.
class SpeiInstructionsSkeleton extends StatelessWidget {
  const SpeiInstructionsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Column(
        key: const ValueKey('spei-skeleton'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SkeletonLine(width: 160, height: 30),
          const SizedBox(height: 8),
          const SkeletonLine(width: 170),
          const SizedBox(height: 28),
          for (var i = 0; i < 5; i++) ...[
            const Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonLine(width: 90, height: 13),
                      SizedBox(height: 6),
                      SkeletonLine(width: 200, height: 11),
                    ],
                  ),
                ),
                ShimmerBox(
                  width: 28,
                  height: 28,
                  borderRadius: BorderRadius.all(Radius.circular(8)),
                ),
              ],
            ),
            const SizedBox(height: 18),
          ],
          const ShimmerBox(
            width: double.infinity,
            height: 52,
            borderRadius: AppRadius.borderMd,
          ),
        ],
      );
}
