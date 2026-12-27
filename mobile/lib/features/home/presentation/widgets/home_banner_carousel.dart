import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/constants/app_assets.dart';

/// Carrusel 16:9 de banners demostrativos.
///
/// Las imágenes se muestran tal cual (sin textos, degradados ni botones
/// superpuestos). Avanza solo cada 5 s, se pausa mientras el usuario
/// desliza y, con reducción de movimiento, cambia sin animación.
class HomeBannerCarousel extends StatefulWidget {
  const HomeBannerCarousel({
    super.key,
    required this.onTap,
    this.banners = AppAssets.homeBanners,
    this.interval = const Duration(seconds: 5),
  });

  final VoidCallback onTap;
  final List<HomeBannerAsset> banners;
  final Duration interval;

  static const double radius = 20;

  @override
  State<HomeBannerCarousel> createState() => _HomeBannerCarouselState();
}

class _HomeBannerCarouselState extends State<HomeBannerCarousel> {
  // Página virtual amplia para deslizar indefinidamente en ambos sentidos.
  static const _loopBase = 10000;

  late final PageController _controller =
      PageController(initialPage: _loopBase * widget.banners.length);
  Timer? _timer;
  int _index = 0;
  bool _userDragging = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _restartTimer();
  }

  void _restartTimer() {
    _timer?.cancel();
    if (widget.banners.length < 2) return;
    _timer = Timer.periodic(widget.interval, (_) => _advance());
  }

  void _advance() {
    if (!mounted || _userDragging || !_controller.hasClients) return;
    final next = (_controller.page ?? _controller.initialPage).round() + 1;
    if (V5Motion.reduceMotion(context)) {
      _controller.jumpToPage(next);
    } else {
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 650),
        curve: V5Motion.standard,
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banners = widget.banners;
    if (banners.isEmpty) return const SizedBox.shrink();
    final dpr = MediaQuery.devicePixelRatioOf(context);

    return Column(
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(HomeBannerCarousel.radius),
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n is ScrollStartNotification && n.dragDetails != null) {
                  _userDragging = true;
                } else if (n is ScrollEndNotification && _userDragging) {
                  _userDragging = false;
                  _restartTimer();
                }
                return false;
              },
              child: PageView.builder(
                controller: _controller,
                onPageChanged: (page) =>
                    setState(() => _index = page % banners.length),
                itemBuilder: (context, page) {
                  final banner = banners[page % banners.length];
                  return LayoutBuilder(
                    builder: (context, c) => Tooltip(
                      message: 'Explorar catálogo',
                      excludeFromSemantics: true,
                      child: Semantics(
                        button: true,
                        image: true,
                        label: '${banner.title}. Explorar catálogo',
                        excludeSemantics: true,
                        child: GestureDetector(
                          onTap: widget.onTap,
                          child: Image.asset(
                            banner.assetPath,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                            cacheWidth: (c.maxWidth * dpr).round(),
                            filterQuality: FilterQuality.medium,
                            gaplessPlayback: true,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: V5Spacing.md),
        _Indicators(count: banners.length, index: _index),
      ],
    );
  }
}

class _Indicators extends StatelessWidget {
  const _Indicators({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final active = isDark ? const Color(0xFFE5A3AE) : V5Colors.burgundy;
    final inactive = isDark
        ? V5Colors.white.withValues(alpha: 0.22)
        : V5Colors.burgundy.withValues(alpha: 0.18);
    final duration = V5Motion.resolve(context, V5Motion.medium);

    return Semantics(
      label: 'Banner ${index + 1} de $count',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: duration,
              curve: V5Motion.standard,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == index ? 20 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: i == index ? active : inactive,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    );
  }
}
