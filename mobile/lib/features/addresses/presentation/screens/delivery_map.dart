import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../../../app/theme/v5_design_system.dart';
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../data/delivery_location.dart';
import '../../domain/entities/delivery_point.dart';
import '../../domain/entities/geo_address.dart';
import 'address_form_screen.dart' show deliveryMapAndroidView, openFreeMapStyle;

typedef AddressMatch = ({String label, DeliveryPoint point});

/// Búsqueda de un domicilio escrito (solo resultados con coordenadas válidas).
Future<List<AddressMatch>> searchDeliveryAddress(String query) async {
  final rows = await DeliveryLocation.search(query);
  return [
    for (final row in rows)
      if (row.point case final point?) (label: row.label, point: point),
  ];
}

/// Igual que [searchDeliveryAddress] pero con los componentes estructurados.
Future<List<GeoAddress>> searchDeliveryAddressDetailed(String query) =>
    DeliveryLocation.search(query);

Future<T?> chooseFromMatches<T>(
  BuildContext context,
  List<T> matches,
  String Function(T) label,
) =>
    AppBottomSheet.show<T>(
      context: context,
      title: 'Confirma el domicilio',
      child: Builder(
        builder: (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final match in matches)
              ListTile(
                leading: const Icon(LucideIcons.mapPin),
                title: Text(label(match)),
                onTap: () => Navigator.pop(ctx, match),
              ),
          ],
        ),
      ),
    );

Future<AddressMatch?> chooseAddressMatch(
  BuildContext context,
  List<AddressMatch> matches,
) =>
    chooseFromMatches(context, matches, (m) => m.label);

/// Punto exacto confirmado en el mapa y la dirección sugerida para él.
class DeliveryMapResult {
  const DeliveryMapResult(this.point, this.address);
  final DeliveryPoint point;
  final GeoAddress? address;
}

/// Selector de ubicación: el marcador permanece fijo en el centro y el
/// cliente mueve el mapa debajo de él hasta la entrada exacta del domicilio.
class DeliveryMap extends StatefulWidget {
  const DeliveryMap({super.key, this.initial, this.locateOnStart = false});
  final DeliveryPoint? initial;
  final bool locateOnStart;

  @override
  State<DeliveryMap> createState() => _DeliveryMapState();
}

class _DeliveryMapState extends State<DeliveryMap> {
  static const _residentialZoom = 17.0;
  static const _minimumZoom = 15.0;

  final query = TextEditingController();
  MapLibreMapController? controller;
  Timer? timeout;
  Timer? reverseDelay;
  bool loaded = false,
      failed = false,
      searching = false,
      locating = false,
      moving = false,
      resolving = false;
  int generation = 0;
  int revision = 0;
  DeliveryPoint? selected;
  GeoAddress? suggestion;
  String? note;
  double zoom = 4;

  /// Precisión del último GPS, visible mientras el mapa no se aleje de él.
  ({DeliveryPoint point, double meters})? accuracy;

  @override
  void initState() {
    super.initState();
    selected = widget.initial;
    if (widget.initial != null) zoom = _residentialZoom;
    watchLoad();
  }

  void watchLoad() {
    timeout?.cancel();
    timeout = Timer(const Duration(seconds: 15), () {
      if (mounted && !loaded) setState(() => failed = true);
    });
  }

  @override
  void dispose() {
    timeout?.cancel();
    reverseDelay?.cancel();
    query.dispose();
    if (locating) {
      unawaited(DeliveryLocation.cancel().catchError((Object _) {}));
    }
    super.dispose();
  }

  Future<void> move(DeliveryPoint point) async {
    if (!mounted) return;
    await controller?.animateCamera(
      CameraUpdate.newLatLngZoom(
        LatLng(point.latitude, point.longitude),
        _residentialZoom,
      ),
      duration: V5Motion.reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 650),
    );
  }

  Future<void> search() async {
    if (query.text.trim().isEmpty || searching) return;
    FocusScope.of(context).unfocus();
    setState(() {
      searching = true;
      note = null;
    });
    try {
      final matches = await searchDeliveryAddressDetailed(query.text.trim());
      if (!mounted) return;
      if (matches.isEmpty) {
        setState(
          () => note =
              'Dirección no encontrada. Ajusta la búsqueda o mueve el mapa.',
        );
        return;
      }
      final result = matches.length == 1
          ? matches.single
          : await chooseFromMatches(context, matches, (m) => m.label);
      if (result?.point case final point?) {
        accuracy = null;
        await move(point);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => note = 'La búsqueda no está disponible. Puedes mover el mapa.',
        );
      }
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  Future<void> locate() async {
    if (locating) return;
    setState(() {
      locating = true;
      note = null;
    });
    try {
      final result = await DeliveryLocation.locate();
      if (!mounted) return;
      accuracy = result.accuracy == null
          ? null
          : (point: result.point, meters: result.accuracy!);
      await move(result.point);
      if (mounted && result.approximate) {
        setState(
          () => note =
              'Ubicación aproximada. Mueve el mapa hasta la entrada de tu domicilio.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => note =
              'Ubicación no disponible. Busca tu dirección o mueve el mapa.',
        );
      }
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  void cameraMoving() {
    if (moving) return;
    revision++;
    reverseDelay?.cancel();
    setState(() {
      moving = true;
      resolving = false;
    });
  }

  void idle() {
    final pos = controller?.cameraPosition;
    if (!mounted || pos == null) return;
    final point = pos.zoom >= _minimumZoom
        ? DeliveryPoint(pos.target.latitude, pos.target.longitude)
        : null;
    final wasMoving = moving;
    final changed = point == null ||
        selected == null ||
        point.latitude != selected!.latitude ||
        point.longitude != selected!.longitude;
    setState(() {
      moving = false;
      zoom = pos.zoom;
      selected = point;
      if (changed) suggestion = null;
      resolving = point != null && (changed || suggestion == null);
    });
    if (point != null && wasMoving) unawaited(HapticFeedback.selectionClick());
    reverseDelay?.cancel();
    final request = ++revision;
    if (point == null || !resolving) return;
    // Debounce: solo se geocodifica cuando el mapa queda quieto.
    reverseDelay = Timer(const Duration(milliseconds: 550), () async {
      GeoAddress? found;
      try {
        found = await DeliveryLocation.reverse(point);
      } catch (_) {
        found = null;
      }
      // Una respuesta tardía de un punto anterior se descarta.
      if (!mounted || request != revision) return;
      setState(() {
        suggestion = found;
        resolving = false;
      });
    });
  }

  double? _accuracyRadiusPixels() {
    final a = accuracy;
    final pos = controller?.cameraPosition;
    if (a == null || pos == null || moving) return null;
    final metersPerPixel = 78271.517 *
        math.cos(pos.target.latitude * math.pi / 180) /
        math.pow(2, pos.zoom);
    final radius = a.meters / metersPerPixel;
    final dLat = (pos.target.latitude - a.point.latitude).abs();
    final dLon = (pos.target.longitude - a.point.longitude).abs();
    if (dLat > 0.0015 || dLon > 0.0015) return null;
    return radius.clamp(18, 140).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final initial = widget.initial;
    final reduce = V5Motion.reduceMotion(context);
    final canConfirm = loaded && !moving && selected != null;
    final radius = _accuracyRadiusPixels();

    return Scaffold(
      backgroundColor: OrderBackdrop.of(context),
      body: Column(
        children: [
          Expanded(
            child: failed
                ? _MapUnavailable(
                    onRetry: () {
                      setState(() {
                        generation++;
                        failed = false;
                        loaded = false;
                        selected = widget.initial;
                      });
                      watchLoad();
                    },
                    onManual: () => Navigator.pop(context),
                  )
                : Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: MapLibreMap(
                          key: ValueKey(generation),
                          androidView: deliveryMapAndroidView,
                          styleString: openFreeMapStyle(context),
                          initialCameraPosition: CameraPosition(
                            target: initial == null
                                ? const LatLng(19.8, -90.3)
                                : LatLng(initial.latitude, initial.longitude),
                            zoom: initial == null ? 7 : _residentialZoom,
                          ),
                          onMapCreated: (value) => controller = value,
                          trackCameraPosition: true,
                          compassEnabled: false,
                          onCameraMove: (_) => cameraMoving(),
                          onCameraIdle: idle,
                          onStyleLoadedCallback: () {
                            timeout?.cancel();
                            if (!mounted) return;
                            setState(() => loaded = true);
                            if (initial == null && widget.locateOnStart) {
                              unawaited(locate());
                            } else if (initial != null) {
                              idle();
                            }
                          },
                        ),
                      ),
                      if (radius != null)
                        IgnorePointer(
                          child: AnimatedContainer(
                            duration:
                                V5Motion.resolve(context, V5Motion.medium),
                            width: radius * 2,
                            height: radius * 2,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: V5Colors.burgundy.withValues(alpha: 0.10),
                              border: Border.all(
                                color:
                                    V5Colors.burgundy.withValues(alpha: 0.35),
                              ),
                            ),
                          ),
                        ),
                      IgnorePointer(
                        child: _CenterPin(lifted: moving, reduceMotion: reduce),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                            child: Row(
                              children: [
                                _RoundButton(
                                  tooltip: 'Regresar',
                                  icon: LucideIcons.arrowLeft,
                                  onPressed: () => Navigator.pop(context),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _SearchField(
                                    controller: query,
                                    searching: searching,
                                    onSubmit: search,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 14,
                        bottom: 30,
                        child: _RoundButton(
                          tooltip: 'Usar mi ubicación',
                          icon: LucideIcons.locateFixed,
                          busy: locating,
                          accent: true,
                          onPressed: loaded && !locating ? locate : null,
                        ),
                      ),
                      const Positioned(
                        left: 10,
                        bottom: 8,
                        child: IgnorePointer(child: _Attribution()),
                      ),
                    ],
                  ),
          ),
          _ConfirmPanel(
            moving: moving,
            resolving: resolving,
            zoomTooFar: loaded && selected == null && !moving,
            suggestion: suggestion,
            note: note,
            onConfirm: canConfirm
                ? () {
                    unawaited(HapticFeedback.lightImpact());
                    Navigator.pop(
                      context,
                      DeliveryMapResult(selected!, suggestion),
                    );
                  }
                : null,
            onManual: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

/// Fondo crema de las pantallas de entrega (sin rediseñar el modo oscuro).
abstract final class OrderBackdrop {
  static Color of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? Theme.of(context).scaffoldBackgroundColor
          : V5Colors.homeCream;
}

class _CenterPin extends StatelessWidget {
  const _CenterPin({required this.lifted, required this.reduceMotion});
  final bool lifted;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 200);
    return SizedBox(
      width: 64,
      height: 110,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Sombra en el suelo: se contrae mientras el marcador se eleva.
          AnimatedContainer(
            duration: duration,
            curve: V5Motion.emphasized,
            width: lifted ? 8 : 14,
            height: lifted ? 3 : 5,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: lifted ? 0.18 : 0.28),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          AnimatedSlide(
            duration: duration,
            curve: lifted ? V5Motion.emphasized : Curves.easeOutBack,
            offset: Offset(0, lifted ? -0.62 : -0.5),
            child: const SizedBox(
              width: 44,
              height: 56,
              child: CustomPaint(painter: _PinPainter()),
            ),
          ),
        ],
      ),
    );
  }
}

class _PinPainter extends CustomPainter {
  const _PinPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = w / 2;
    final path = Path()
      ..moveTo(w / 2, h)
      ..cubicTo(w * 0.32, h * 0.78, 0, h * 0.6, 0, r)
      ..arcToPoint(Offset(w, r), radius: Radius.circular(r))
      ..cubicTo(w, h * 0.6, w * 0.68, h * 0.78, w / 2, h)
      ..close();
    canvas.drawShadow(path, Colors.black, 4, false);
    canvas.drawPath(path, Paint()..color = V5Colors.burgundy);
    canvas.drawCircle(
      Offset(w / 2, r),
      r * 0.36,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.busy = false,
    this.accent = false,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool busy;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final color = accent ? V5Colors.burgundy : V5Colors.lightTextPrimary;
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 3,
      shadowColor: Colors.black26,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: busy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: V5Colors.burgundy,
                ),
              )
            : Icon(icon, size: 20, color: color),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.searching,
    required this.onSubmit,
  });
  final TextEditingController controller;
  final bool searching;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(16),
      child: TextField(
        controller: controller,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => onSubmit(),
        style: V5Typography.body.copyWith(color: V5Colors.lightTextPrimary),
        decoration: InputDecoration(
          hintText: 'Buscar una dirección',
          hintStyle: V5Typography.body.copyWith(
            color: V5Colors.lightTextMuted,
          ),
          prefixIcon: const Icon(
            LucideIcons.search,
            size: 18,
            color: V5Colors.lightTextSecondary,
          ),
          suffixIcon: searching
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : IconButton(
                  tooltip: 'Buscar',
                  onPressed: onSubmit,
                  icon: const Icon(
                    LucideIcons.arrowRight,
                    size: 18,
                    color: V5Colors.burgundy,
                  ),
                ),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }
}

class _Attribution extends StatelessWidget {
  const _Attribution();

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            '© OpenFreeMap · © OpenStreetMap contributors',
            style: TextStyle(fontSize: 10, color: Color(0xFF555555)),
          ),
        ),
      );
}

class _ConfirmPanel extends StatelessWidget {
  const _ConfirmPanel({
    required this.moving,
    required this.resolving,
    required this.zoomTooFar,
    required this.suggestion,
    required this.note,
    required this.onConfirm,
    required this.onManual,
  });

  final bool moving;
  final bool resolving;
  final bool zoomTooFar;
  final GeoAddress? suggestion;
  final String? note;
  final VoidCallback? onConfirm;
  final VoidCallback onManual;

  @override
  Widget build(BuildContext context) {
    final duration = V5Motion.resolve(context, V5Motion.fast);
    final address = suggestion;
    final Widget body;
    if (zoomTooFar) {
      body = const _PanelLine(
        key: ValueKey('far'),
        title: 'Acerca el mapa a tu domicilio',
        subtitle: 'Necesitamos un zoom de calle para ubicar la entrada.',
      );
    } else if (moving || resolving) {
      body = const _PanelSkeleton(key: ValueKey('loading'));
    } else if (address != null) {
      body = _PanelLine(
        key: ValueKey(address.label),
        title: address.headline,
        subtitle: address.area,
      );
    } else {
      body = const _PanelLine(
        key: ValueKey('none'),
        title: 'Punto seleccionado',
        subtitle:
            'No encontramos una dirección para este punto. Podrás escribirla.',
      );
    }

    return Material(
      color: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      elevation: 12,
      shadowColor: Colors.black26,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '¿Aquí entregamos tu pedido?',
                style: V5Typography.body.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: V5Colors.lightTextPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: AnimatedSwitcher(
                  duration: duration,
                  child: body,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                note ??
                    'Mueve el mapa para señalar la entrada exacta de tu domicilio.',
                style: V5Typography.caption.copyWith(
                  color: V5Colors.lightTextSecondary,
                ),
              ),
              const SizedBox(height: 14),
              V5PrimaryButton(
                label: 'Confirmar ubicación',
                onPressed: onConfirm,
              ),
              TextButton(
                onPressed: onManual,
                style: TextButton.styleFrom(
                  foregroundColor: V5Colors.burgundy,
                  minimumSize: const Size.fromHeight(44),
                ),
                child: const Text('Introducir dirección manualmente'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PanelLine extends StatelessWidget {
  const _PanelLine({super.key, required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(LucideIcons.mapPin, size: 18, color: V5Colors.burgundy),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: V5Typography.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: V5Colors.lightTextPrimary,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: V5Typography.caption.copyWith(
                      color: V5Colors.lightTextSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
}

class _PanelSkeleton extends StatelessWidget {
  const _PanelSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    Widget bar(double width) => Container(
          width: width,
          height: 12,
          decoration: BoxDecoration(
            color: const Color(0xFFEFEAE3),
            borderRadius: BorderRadius.circular(6),
          ),
        );
    return Semantics(
      label: 'Buscando la dirección del punto',
      child: Row(
        children: [
          const Icon(LucideIcons.mapPin, size: 18, color: V5Colors.burgundy),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [bar(180), const SizedBox(height: 8), bar(120)],
          ),
        ],
      ),
    );
  }
}

class _MapUnavailable extends StatelessWidget {
  const _MapUnavailable({required this.onRetry, required this.onManual});
  final VoidCallback onRetry;
  final VoidCallback onManual;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.mapPinOff, color: V5Colors.burgundy),
                const SizedBox(height: 8),
                const Text('Mapa no disponible'),
                TextButton(onPressed: onRetry, child: const Text('Reintentar')),
                TextButton(
                  onPressed: onManual,
                  child: const Text('Introducir dirección manualmente'),
                ),
              ],
            ),
          ),
        ),
      );
}
