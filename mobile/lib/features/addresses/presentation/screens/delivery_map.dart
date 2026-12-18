import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../data/delivery_location.dart';
import '../../domain/entities/delivery_point.dart';

typedef AddressMatch = ({String label, DeliveryPoint point});

Future<List<AddressMatch>> searchDeliveryAddress(String query) async {
  final rows = await const MethodChannel('dulcegestion/delivery_location')
      .invokeListMethod<dynamic>('search', query)
      .timeout(const Duration(seconds: 12));
  return [
    for (final row in rows ?? [])
      if (row is Map &&
          row['label'] is String &&
          (row['label'] as String).trim().isNotEmpty)
        if (DeliveryPoint.parse('${row['lat']},${row['lon']}')
            case final point?)
          (label: row['label'] as String, point: point),
  ];
}

Future<AddressMatch?> chooseAddressMatch(
  BuildContext context,
  List<AddressMatch> matches,
) =>
    AppBottomSheet.show<AddressMatch>(
      context: context,
      title: 'Confirma el domicilio',
      child: Builder(
        builder: (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final match in matches)
              ListTile(
                leading: const Icon(Icons.place_outlined),
                title: Text(match.label),
                onTap: () => Navigator.pop(ctx, match),
              ),
          ],
        ),
      ),
    );

class DeliveryMap extends StatefulWidget {
  const DeliveryMap({super.key, this.initial});
  final DeliveryPoint? initial;
  @override
  State<DeliveryMap> createState() => _DeliveryMapState();
}

class _DeliveryMapState extends State<DeliveryMap> {
  final query = TextEditingController();
  MapLibreMapController? controller;
  Timer? timeout;
  bool loaded = false,
      failed = false,
      searching = false,
      locating = false,
      moving = false;
  int generation = 0;
  DeliveryPoint? selected;
  String? note, nearby;
  Timer? reverseDelay;
  int revision = 0;
  @override
  void initState() {
    super.initState();
    selected = widget.initial;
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
        17,
      ),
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
      final matches = await searchDeliveryAddress(query.text.trim());
      if (!mounted) return;
      if (matches.isEmpty) {
        setState(
          () => note =
              'Dirección no encontrada. Ajusta la búsqueda o mueve el mapa.',
        );
        return;
      }
      final result = await chooseAddressMatch(context, matches);
      if (result != null) await move(result.point);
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
    setState(() => locating = true);
    try {
      final result = await DeliveryLocation.locate();
      await move(result.point);
      if (mounted) {
        setState(
          () => note = result.approximate
              ? 'Ubicación aproximada. Ajusta el marcador.'
              : null,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => note =
              'Ubicación no disponible. Puedes elegir el punto en el mapa.',
        );
      }
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  void idle() {
    final pos = controller?.cameraPosition;
    if (!mounted || pos == null) return;
    setState(() {
      moving = false;
      selected = pos.zoom >= 15
          ? DeliveryPoint(pos.target.latitude, pos.target.longitude)
          : null;
    });
    reverseDelay?.cancel();
    final request = ++revision;
    final point = selected;
    if (point == null) return;
    reverseDelay = Timer(const Duration(milliseconds: 550), () async {
      try {
        final rows = await const MethodChannel('dulcegestion/delivery_location')
            .invokeListMethod<dynamic>('reverse', {
          'lat': point.latitude,
          'lon': point.longitude,
        }).timeout(const Duration(seconds: 8));
        final row = rows?.firstOrNull;
        if (mounted && request == revision && row is Map) {
          setState(() => nearby = row['label'] as String?);
        }
      } catch (_) {
        /* El punto sigue disponible para completar el domicilio manualmente. */
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final initial = widget.initial;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(title: const Text('Elegir en el mapa')),
      body: SafeArea(
        child: Column(
          children: [
            if (!failed)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  controller: query,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => search(),
                  decoration: InputDecoration(
                    labelText: 'Buscar dirección',
                    suffixIcon: IconButton(
                      tooltip: 'Buscar',
                      onPressed: searching ? null : search,
                      icon: const Icon(Icons.search),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: failed
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.map_outlined),
                          const Text('Mapa no disponible'),
                          TextButton(
                            onPressed: () {
                              setState(() {
                                generation++;
                                failed = false;
                                loaded = false;
                                selected = null;
                              });
                              watchLoad();
                            },
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    )
                  : Stack(
                      alignment: Alignment.center,
                      children: [
                        MapLibreMap(
                          key: ValueKey(generation),
                          styleString:
                              'https://tiles.openfreemap.org/styles/${dark ? 'dark' : 'positron'}',
                          initialCameraPosition: CameraPosition(
                            target: initial == null
                                ? const LatLng(23.6, -102.5)
                                : LatLng(initial.latitude, initial.longitude),
                            zoom: initial == null ? 4 : 17,
                          ),
                          onMapCreated: (value) => controller = value,
                          trackCameraPosition: true,
                          onCameraMove: (pos) {
                            if (!moving) {
                              revision++;
                              reverseDelay?.cancel();
                              setState(() {
                                moving = true;
                                nearby = null;
                              });
                            }
                          },
                          onCameraIdle: idle,
                          onStyleLoadedCallback: () {
                            timeout?.cancel();
                            if (mounted) setState(() => loaded = true);
                          },
                        ),
                        Positioned(
                          right: 8,
                          bottom: 8,
                          child: Material(
                            borderRadius: BorderRadius.circular(14),
                            child: Column(
                              children: [
                                IconButton(
                                  tooltip: 'Acercar',
                                  onPressed: loaded
                                      ? () => controller?.animateCamera(
                                            CameraUpdate.zoomIn(),
                                          )
                                      : null,
                                  icon: const Icon(Icons.add),
                                ),
                                IconButton(
                                  tooltip: 'Alejar',
                                  onPressed: loaded
                                      ? () => controller?.animateCamera(
                                            CameraUpdate.zoomOut(),
                                          )
                                      : null,
                                  icon: const Icon(Icons.remove),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const IgnorePointer(
                          child: FractionalTranslation(
                            translation: Offset(0, -.5),
                            child: Icon(
                              Icons.location_on,
                              size: 40,
                              color: Color(0xff9b4926),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: FloatingActionButton.small(
                            heroTag: null,
                            tooltip: 'Usar mi ubicación',
                            onPressed: loaded && !locating ? locate : null,
                            child: const Icon(Icons.my_location),
                          ),
                        ),
                      ],
                    ),
            ),
            if (nearby != null && !failed)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  nearby!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (note != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(note!, textAlign: TextAlign.center),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!failed)
                    FilledButton(
                      onPressed: loaded && !moving && selected != null
                          ? () => Navigator.pop(context, selected)
                          : null,
                      child: Text(
                        selected == null
                            ? 'Acerca el mapa al domicilio'
                            : 'Confirmar ubicación',
                      ),
                    ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Ingresar dirección manualmente'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
