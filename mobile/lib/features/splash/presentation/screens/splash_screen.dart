import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Indica al router cuándo concluyó la secuencia visual del splash para
/// permitir una transición continua sin bloquear `restoreSession()`.
final splashAnimationDoneProvider = StateProvider<bool>((ref) => false);

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with TickerProviderStateMixin {
  static const Duration _totalDuration = Duration(milliseconds: 2500);

  late final AnimationController _controller;
  late final AnimationController _waitingBreathController;

  // Fase 1: Aparición natural del rostro en el centro sobre fondo blanco.
  late final Animation<double> _mascotFade;
  late final Animation<double> _mascotIntroScale;

  // Fase 2: Desplazamiento y ajuste progresivo hacia la composición de marca.
  late final Animation<double> _lockupShift;

  // Fase 3: Expansión circular del borgoña y revelación del wordmark blanco.
  late final Animation<double> _circleReveal;
  late final Animation<double> _wordmarkReveal;
  late final Animation<double> _wordmarkFade;

  // Respiración sutil únicamente si el servidor tarda tras concluir la secuencia.
  late final Animation<double> _waitingBreath;

  bool _started = false;
  bool _systemUiBurgundy = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: _totalDuration,
    );

    _waitingBreathController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _waitingBreath = Tween<double>(begin: 1.0, end: 0.965).animate(
      CurvedAnimation(
        parent: _waitingBreathController,
        curve: Curves.easeInOutSine,
      ),
    );

    _mascotFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.22, curve: Curves.easeOutCubic),
    );
    _mascotIntroScale = Tween<double>(begin: 0.84, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.28, curve: V5Motion.decelerate),
      ),
    );
    _lockupShift = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.26, 0.62, curve: Curves.easeInOutCubic),
    );
    _circleReveal = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.32, 0.78, curve: Curves.easeInOutCubic),
    );
    _wordmarkReveal = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.46, 0.82, curve: V5Motion.decelerate),
    );
    _wordmarkFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.46, 0.72, curve: Curves.easeOutCubic),
    );

    _controller.addListener(_syncSystemUiIfNeeded);
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        ref.read(splashAnimationDoneProvider.notifier).state = true;
        // Si restoreSession() sigue esperando red, mantiene un pulso sutil
        // para que la interfaz nunca parezca congelada.
        if (ref.read(authProvider).status == AuthStatus.initializing) {
          _waitingBreathController.repeat(reverse: true);
        }
      }
    });

    // Inicia restoreSession() de forma asíncrona sin competir con el primer frame.
    Future<void>.microtask(() {
      if (mounted) {
        ref.read(authProvider.notifier).restoreSession();
      }
    });
  }

  void _syncSystemUiIfNeeded() {
    final shouldBeBurgundy = _circleReveal.value > 0.58;
    if (shouldBeBurgundy == _systemUiBurgundy) return;
    _systemUiBurgundy = shouldBeBurgundy;
    SystemChrome.setSystemUIOverlayStyle(
      shouldBeBurgundy
          ? SystemUiOverlayStyle.light.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: V5Colors.burgundy,
              systemNavigationBarIconBrightness: Brightness.light,
            )
          : SystemUiOverlayStyle.dark.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: V5Colors.white,
              systemNavigationBarIconBrightness: Brightness.dark,
            ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    final reduceMotion = V5Motion.reduceMotion(context);
    if (reduceMotion) {
      _controller.value = 1.0;
      _syncSystemUiIfNeeded();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(splashAnimationDoneProvider.notifier).state = true;
        }
      });
      return;
    }

    unawaited(_precacheAndStart());
  }

  Future<void> _precacheAndStart() async {
    try {
      // Precarga el rostro WebP y el wordmark SVG en caché antes de arrancar
      // el controlador para eliminar tirones por decodificación en el primer frame.
      await Future.wait<void>([
        precacheImage(const AssetImage(AppAssets.mascotAvatar), context),
        _precacheWordmarkSvg(),
      ]).timeout(const Duration(milliseconds: 220));
    } catch (_) {
      // Si la precarga excede el presupuesto, arranca sin bloquear.
    }
    if (!mounted) return;
    unawaited(_controller.forward());
  }

  Future<void> _precacheWordmarkSvg() async {
    const loader = SvgAssetLoader(AppAssets.logoWordmark);
    await svg.cache.putIfAbsent(
      loader.cacheKey(null),
      () => loader.loadBytes(null),
    );
  }

  @override
  void dispose() {
    _controller.removeListener(_syncSystemUiIfNeeded);
    _controller.dispose();
    _waitingBreathController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    final isCompact = media.width < 360;

    // Proporciones calibradas: conjunto centrado al ~78% del ancho disponible,
    // avatar ~30% más grande, wordmark ~8% más amplio y separación reducida ~40%.
    final totalLockupWidth = (media.width * 0.78).clamp(260.0, 340.0);
    final gap = isCompact ? 7.0 : 8.5;
    final mascotFinalSize = (totalLockupWidth * 0.285).clamp(74.0, 92.0);
    final wordmarkWidth =
        (totalLockupWidth - mascotFinalSize - gap).clamp(178.0, 240.0);
    final mascotStartSize = (mascotFinalSize * 1.48).clamp(112.0, 134.0);

    final mascotTargetDx = -(totalLockupWidth / 2) + (mascotFinalSize / 2);
    final wordmarkCenterDx = (totalLockupWidth / 2) - (wordmarkWidth / 2);
    final scaleRatio = mascotFinalSize / mascotStartSize;

    // Capas estáticas en RepaintBoundary: se rasterizan una sola vez en GPU
    // y se animan únicamente con Transform / Opacity / ClipRect a 60 FPS.
    final mascotLayer = RepaintBoundary(
      child: SizedBox(
        width: mascotStartSize,
        height: mascotStartSize,
        child: Image.asset(
          AppAssets.mascotAvatar,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          cacheWidth: (mascotStartSize * MediaQuery.devicePixelRatioOf(context))
              .round(),
          semanticLabel: 'DulceGestión',
        ),
      ),
    );

    final wordmarkLayer = RepaintBoundary(
      child: Hero(
        tag: 'dg-v5-wordmark',
        child: V5Wordmark(
          width: wordmarkWidth,
          color: V5Colors.white,
        ),
      ),
    );

    return Scaffold(
      backgroundColor: V5Colors.white,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Expansión circular transitoria del borgoña en capa aislada.
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: _circleReveal,
              builder: (context, _) {
                final progress = _circleReveal.value;
                if (progress <= 0.0) return const SizedBox.shrink();
                return CustomPaint(
                  painter: _BurgundyRevealPainter(
                    progress: progress,
                    color: V5Colors.burgundy,
                  ),
                  size: Size.infinite,
                );
              },
            ),
          ),

          // Composición de marca integrada y centrada.
          Center(
            child: ScaleTransition(
              scale: _waitingBreath,
              child: SizedBox(
                width: media.width,
                height: mascotStartSize + 24,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Wordmark original blanco revelado de forma fluida.
                    AnimatedBuilder(
                      animation: _controller,
                      child: wordmarkLayer,
                      builder: (context, child) {
                        final reveal = _wordmarkReveal.value;
                        if (reveal <= 0.0) return const SizedBox.shrink();
                        final slideDx = (1.0 - reveal) * 14.0;
                        return Transform.translate(
                          offset: Offset(wordmarkCenterDx + slideDx, 0),
                          child: Opacity(
                            opacity: _wordmarkFade.value,
                            child: ClipRect(
                              clipper: _HorizontalRevealClipper(
                                fraction: reveal,
                              ),
                              child: child,
                            ),
                          ),
                        );
                      },
                    ),

                    // Rostro original del personaje pastelero (escala GPU sin relayout).
                    AnimatedBuilder(
                      animation: _controller,
                      child: mascotLayer,
                      builder: (context, child) {
                        final shift = _lockupShift.value;
                        final currentScale = _mascotIntroScale.value *
                            (1.0 + (scaleRatio - 1.0) * shift);
                        return Transform.translate(
                          offset: Offset(mascotTargetDx * shift, 0),
                          child: Opacity(
                            opacity: _mascotFade.value,
                            child: Transform.scale(
                              scale: currentScale,
                              child: child,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BurgundyRevealPainter extends CustomPainter {
  const _BurgundyRevealPainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius =
        math.sqrt(size.width * size.width + size.height * size.height) * 0.56;
    final radius = maxRadius * progress;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    if (progress >= 0.999) {
      canvas.drawRect(Offset.zero & size, paint);
    } else {
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BurgundyRevealPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class _HorizontalRevealClipper extends CustomClipper<Rect> {
  const _HorizontalRevealClipper({required this.fraction});

  final double fraction;

  @override
  Rect getClip(Size size) {
    return Rect.fromLTWH(
      0,
      0,
      size.width * fraction.clamp(0.0, 1.0),
      size.height,
    );
  }

  @override
  bool shouldReclip(covariant _HorizontalRevealClipper oldClipper) =>
      oldClipper.fraction != fraction;
}
