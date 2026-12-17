import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_durations.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_shadows.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme_extensions.dart';
import '../../../core/config/app_config.dart';
import '../../../core/constants/app_assets.dart';
import '../loading/app_skeletons.dart';

/// Renderizador consistente para recursos vectoriales SVG oficiales.
class AppSvgAsset extends StatelessWidget {
  const AppSvgAsset(
    this.assetPath, {
    super.key,
    this.width,
    this.height,
    this.color,
    this.fit = BoxFit.contain,
    this.semanticsLabel,
    this.excludeFromSemantics = false,
  });

  final String assetPath;
  final double? width;
  final double? height;
  final Color? color;
  final BoxFit fit;
  final String? semanticsLabel;
  final bool excludeFromSemantics;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      assetPath,
      width: width,
      height: height,
      fit: fit,
      semanticsLabel: semanticsLabel,
      excludeFromSemantics: excludeFromSemantics,
      colorFilter:
          color != null ? ColorFilter.mode(color!, BlendMode.srcIn) : null,
    );
  }
}

class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = AppRadius.borderMd,
    this.memCacheWidth = 600,
  });

  final String? imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius borderRadius;
  final int memCacheWidth;

  @override
  Widget build(BuildContext context) {
    final url = imageUrl?.trim();
    final uri = Uri.tryParse(url ?? '');
    final placeholder = Container(
      width: width,
      height: height,
      color: context.dulce.searchFill,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: AppSvgAsset(
        AppAssets.productPlaceholder,
        width: width != null && width!.isFinite ? width! * 0.54 : 64,
        height: height != null && height!.isFinite ? height! * 0.54 : 64,
        excludeFromSemantics: true,
      ),
    );

    final allowHttp = AppConfig.environment == AppEnvironment.development;
    if (url == null ||
        uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        (uri.scheme != 'https' && !(allowHttp && uri.scheme == 'http'))) {
      return ClipRRect(borderRadius: borderRadius, child: placeholder);
    }

    return ClipRRect(
      borderRadius: borderRadius,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final logicalWidth =
              width != null && width!.isFinite ? width! : constraints.maxWidth;
          final decodeWidth = logicalWidth.isFinite
              ? (logicalWidth * MediaQuery.devicePixelRatioOf(context))
                  .ceil()
                  .clamp(1, memCacheWidth)
              : memCacheWidth;
          return CachedNetworkImage(
            imageUrl: url,
            width: width,
            height: height,
            fit: fit,
            memCacheWidth: decodeWidth,
            fadeInDuration:
                AppDurations.resolve(context, AppDurations.component),
            fadeOutDuration: AppDurations.resolve(context, AppDurations.micro),
            placeholder: (_, __) => ShimmerBox(
              width: width ?? constraints.maxWidth,
              height: height ??
                  (constraints.hasBoundedHeight ? constraints.maxHeight : 0),
              borderRadius: borderRadius,
            ),
            errorWidget: (_, __, ___) => placeholder,
          );
        },
      ),
    );
  }
}

class ProductImageGallery extends StatefulWidget {
  const ProductImageGallery({
    super.key,
    required this.images,
    this.heroTag,
    this.height = 320,
  });

  final List<String?> images;
  final String? heroTag;
  final double height;

  @override
  State<ProductImageGallery> createState() => _ProductImageGalleryState();
}

class _ProductImageGalleryState extends State<ProductImageGallery> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final list = widget.images.isEmpty ? [null] : widget.images;
    return Column(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: AppRadius.borderXxl,
            boxShadow: isDark ? AppShadows.cardDark : AppShadows.cardLight,
          ),
          child: SizedBox(
            height: widget.height,
            width: double.infinity,
            child: PageView.builder(
              controller: _controller,
              itemCount: list.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) {
                final img = AppNetworkImage(
                  imageUrl: list[i],
                  width: double.infinity,
                  height: widget.height,
                  borderRadius: AppRadius.borderXxl,
                  memCacheWidth: 1080,
                );
                if (i == 0 && widget.heroTag != null) {
                  return Hero(tag: widget.heroTag!, child: img);
                }
                return img;
              },
            ),
          ),
        ),
        if (list.length > 1) ...[
          const SizedBox(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(list.length, (i) {
              final active = i == _index;
              return AnimatedContainer(
                duration: AppDurations.resolve(context, AppDurations.micro),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 22 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: active
                      ? Theme.of(context).colorScheme.primary
                      : context.dulce.border,
                  borderRadius: AppRadius.borderPill,
                ),
              );
            }),
          ),
        ],
      ],
    );
  }
}

/// Carrusel fotográfico editorial con los seis banners oficiales de DulceGestión.
/// Prioriza la fotografía del producto, usa un degradado inferior sutil para
/// legibilidad y nunca muestra descuentos o promociones inexistentes.
class BannerCarousel extends StatefulWidget {
  const BannerCarousel({
    super.key,
    required this.onExplore,
    this.banners = AppAssets.homeBanners,
    this.autoPlayInterval = const Duration(seconds: 5),
  });

  final VoidCallback onExplore;
  final List<HomeBannerAsset> banners;
  final Duration autoPlayInterval;

  @override
  State<BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<BannerCarousel> {
  final PageController _controller = PageController();
  Timer? _timer;
  int _currentIndex = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _configureAutoPlay();
  }

  @override
  void didUpdateWidget(covariant BannerCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlayInterval != widget.autoPlayInterval ||
        oldWidget.banners.length != widget.banners.length) {
      _configureAutoPlay();
    }
  }

  void _configureAutoPlay() {
    _timer?.cancel();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion || widget.banners.length <= 1) return;
    _timer = Timer.periodic(widget.autoPlayInterval, (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_currentIndex + 1) % widget.banners.length;
      _controller.animateToPage(
        next,
        duration: AppDurations.screen,
        curve: Curves.easeInOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final bannerHeight = (204 + (scale - 1).clamp(0.0, 1.5) * 116).clamp(
      204.0,
      348.0,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(
            borderRadius: AppRadius.borderXxl,
            boxShadow: AppShadows.heroBanner,
          ),
          child: ClipRRect(
            borderRadius: AppRadius.borderXxl,
            child: SizedBox(
              height: bannerHeight,
              width: double.infinity,
              child: PageView.builder(
                controller: _controller,
                itemCount: widget.banners.length,
                onPageChanged: (index) => setState(() => _currentIndex = index),
                itemBuilder: (context, index) {
                  final banner = widget.banners[index];
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      GestureDetector(
                        excludeFromSemantics: true,
                        onTap: widget.onExplore,
                        child: Image.asset(
                          banner.assetPath,
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                        ),
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Color(0xCE230910)],
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 20, 12, 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    excludeFromSemantics: true,
                                    onTap: widget.onExplore,
                                    child: Text(
                                      banner.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.headlineSmall
                                          ?.copyWith(
                                        color: Colors.white,
                                        height: 1.1,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                IconButton.filled(
                                  key: const ValueKey('home-banner-cta'),
                                  tooltip: 'Explorar catálogo',
                                  onPressed: widget.onExplore,
                                  style: IconButton.styleFrom(
                                    shape: const CircleBorder(),
                                    minimumSize: const Size.square(48),
                                    backgroundColor: Colors.white,
                                    foregroundColor: AppColors.burgundy,
                                  ),
                                  icon: const Icon(LucideIcons.arrowRight),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.banners.length, (i) {
            final active = i == _currentIndex;
            return GestureDetector(
              onTap: () {
                if (!_controller.hasClients) return;
                final duration =
                    AppDurations.resolve(context, AppDurations.component);
                if (duration == Duration.zero) {
                  _controller.jumpToPage(i);
                } else {
                  _controller.animateToPage(
                    i,
                    duration: duration,
                    curve: Curves.easeOutCubic,
                  );
                }
              },
              child: AnimatedContainer(
                duration: AppDurations.resolve(context, AppDurations.micro),
                margin: const EdgeInsets.symmetric(horizontal: 3.5),
                width: active ? 22 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color:
                      active ? theme.colorScheme.primary : context.dulce.border,
                  borderRadius: AppRadius.borderPill,
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}
