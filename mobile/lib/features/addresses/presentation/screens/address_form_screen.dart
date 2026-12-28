import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../orders/presentation/widgets/orders_ui.dart';
import '../../data/delivery_location.dart';
import '../../domain/entities/customer_address.dart';
import '../../domain/entities/delivery_point.dart';
import '../../domain/entities/geo_address.dart';
import '../providers/addresses_provider.dart';
import 'delivery_map.dart';

/// Alta y edición de un domicilio con la ubicación antes que la captura.
///
/// GPS y búsqueda devuelven componentes estructurados que solo rellenan
/// campos vacíos o sugeridos antes; lo corregido a mano nunca se pisa.
class AddressFormScreen extends ConsumerStatefulWidget {
  const AddressFormScreen({
    super.key,
    this.existing,
    this.startLocation = false,
    this.startMap = false,
  });
  final CustomerAddress? existing;
  final bool startLocation, startMap;

  @override
  ConsumerState<AddressFormScreen> createState() => _AddressFormScreenState();
}

class _AddressFormScreenState extends ConsumerState<AddressFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _aliasCtrl;
  late final TextEditingController _recipientCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _streetCtrl;
  late final TextEditingController _extCtrl;
  late final TextEditingController _intCtrl;
  late final TextEditingController _coloniaCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _stateCtrl;
  late final TextEditingController _cpCtrl;
  late final TextEditingController _refCtrl;
  final _searchCtrl = TextEditingController();

  late final Map<AddressField, TextEditingController> _postal;

  AddressKind _kind = AddressKind.home;
  bool _isDefault = false;
  bool _noNumber = false;
  bool _saving = false;
  bool _locating = false;
  bool _justLocated = false;
  Timer? _locatedTimer;
  bool _searching = false;
  bool _applying = false;

  DeliveryPoint? _point;
  bool _approximate = false;
  bool _confirmedOnMap = false;
  GeoAddress? _detected;
  String? _locatedLocality;
  String? _locationProblem;
  String? _locationNotice;

  /// Campos que el usuario escribió o corrigió: nunca se sobrescriben.
  final Set<AddressField> _edited = {};

  /// Campos rellenados por la última sugerencia (para la animación).
  Set<AddressField> _autofilled = {};
  int _fillRevision = 0;

  bool get _busy => _saving || _locating || _searching;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _aliasCtrl = TextEditingController(text: e?.alias ?? '');
    _recipientCtrl = TextEditingController(text: e?.recipient ?? '');
    _phoneCtrl = TextEditingController(text: e?.phone ?? '');
    _streetCtrl = TextEditingController(text: e?.street ?? '');
    _extCtrl = TextEditingController(
      text: e?.exteriorNumber == 'S/N' ? '' : e?.exteriorNumber ?? '',
    );
    _noNumber = e?.exteriorNumber.trim().toUpperCase() == 'S/N';
    _intCtrl = TextEditingController(text: e?.interiorNumber ?? '');
    _coloniaCtrl = TextEditingController(text: e?.neighborhood ?? '');
    _cityCtrl = TextEditingController(text: e?.municipality ?? '');
    _stateCtrl = TextEditingController(text: e?.stateName ?? '');
    _cpCtrl = TextEditingController(text: e?.postalCode ?? '');
    _refCtrl = TextEditingController(text: e?.references ?? '');
    _postal = {
      AddressField.street: _streetCtrl,
      AddressField.exteriorNumber: _extCtrl,
      AddressField.neighborhood: _coloniaCtrl,
      AddressField.municipality: _cityCtrl,
      AddressField.state: _stateCtrl,
      AddressField.postalCode: _cpCtrl,
    };
    for (final entry in _postal.entries) {
      // Lo que ya existía en un domicilio guardado cuenta como dato del
      // cliente: la ubicación solo completa lo que falte.
      if (entry.value.text.trim().isNotEmpty) _edited.add(entry.key);
      entry.value.addListener(() {
        if (_applying) return;
        _edited.add(entry.key);
        if (_autofilled.remove(entry.key)) setState(() {});
      });
    }
    if (e != null) {
      _kind = e.kind;
      _isDefault = e.isDefault;
      if (e.latitude != 0 || e.longitude != 0) {
        _point = DeliveryPoint(e.latitude, e.longitude);
        _confirmedOnMap = true;
      }
    } else {
      _aliasCtrl.text = _kind.label;
      final profile = ref.read(authProvider).profile;
      if (profile != null) {
        _recipientCtrl.text = profile.fullName;
        _phoneCtrl.text = profile.phone?.trim() ?? '';
      }
    }
    if (widget.startMap) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_chooseMap());
      });
    } else if (widget.startLocation) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_useLocation());
      });
    }
  }

  @override
  void dispose() {
    _locatedTimer?.cancel();
    if (_locating) {
      unawaited(DeliveryLocation.cancel().catchError((Object _) {}));
    }
    for (final c in [
      _aliasCtrl,
      _recipientCtrl,
      _phoneCtrl,
      _streetCtrl,
      _extCtrl,
      _intCtrl,
      _coloniaCtrl,
      _cityCtrl,
      _stateCtrl,
      _cpCtrl,
      _refCtrl,
      _searchCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Aplica los componentes de [address] sin pisar correcciones manuales.
  void _applySuggestion(GeoAddress? address) {
    if (address == null) return;
    final current = {
      for (final entry in _postal.entries) entry.key: entry.value.text,
    };
    final fill = mergeAddressSuggestions(
      current: current,
      suggestions: address.suggestions,
      editedByUser: _edited,
    );
    _applying = true;
    for (final entry in fill.entries) {
      _postal[entry.key]!.text = entry.value;
    }
    _applying = false;
    setState(() {
      _detected = address;
      _locatedLocality = address.municipality == null ? address.locality : null;
      _autofilled = fill.keys.toSet();
      _fillRevision++;
      if (fill.containsKey(AddressField.exteriorNumber)) _noNumber = false;
    });
  }

  Future<void> _useLocation() async {
    if (_busy) return;
    setState(() {
      _locating = true;
      _locationProblem = null;
      _locationNotice = null;
    });
    try {
      final result = await DeliveryLocation.locate();
      if (!mounted) return;
      _showLocated();
      setState(() {
        _point = result.point;
        _approximate = result.approximate;
        _confirmedOnMap = false;
        _locationNotice = result.approximate
            ? 'Ubicación aproximada. Ajusta el punto en el mapa antes de guardar.'
            : null;
      });
      GeoAddress? address;
      try {
        address = await DeliveryLocation.reverse(result.point);
      } catch (_) {
        address = null;
      }
      if (!mounted) return;
      if (address == null || !address.hasComponents) {
        setState(
          () => _locationNotice = [
            if (result.approximate) 'Ubicación aproximada.',
            'No encontramos la dirección de este punto. Completa los campos manualmente.',
          ].join(' '),
        );
      } else {
        unawaited(HapticFeedback.lightImpact());
        _applySuggestion(address);
      }
    } on TimeoutException {
      if (mounted) setState(() => _locationProblem = 'timeout');
    } on PlatformException catch (error) {
      if (mounted) setState(() => _locationProblem = error.code);
    } on MissingPluginException {
      if (mounted) setState(() => _locationProblem = 'unavailable');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  /// Check verde temporal «Ubicación obtenida» (solo presentación).
  void _showLocated() {
    _locatedTimer?.cancel();
    setState(() => _justLocated = true);
    _locatedTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _justLocated = false);
    });
  }

  Future<void> _openLocationSettings(String reason) async {
    try {
      await DeliveryLocation.openSettings(reason);
    } on PlatformException {
      if (mounted) setState(() => _locationProblem = 'unavailable');
    }
  }

  Future<void> _chooseMap() async {
    final result = await Navigator.push<DeliveryMapResult>(
      context,
      MaterialPageRoute(
        builder: (_) => DeliveryMap(
          initial: _point,
          locateOnStart: _point == null,
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _point = result.point;
      _approximate = false;
      _confirmedOnMap = true;
      _locationProblem = null;
      _locationNotice = null;
    });
    _applySuggestion(result.address);
  }

  Future<void> _searchAddress() async {
    if (_busy) return;
    final query = _searchCtrl.text.trim().isNotEmpty
        ? _searchCtrl.text.trim()
        : [
            _streetCtrl,
            _extCtrl,
            _coloniaCtrl,
            _cpCtrl,
            _cityCtrl,
            _stateCtrl,
          ]
            .map((field) => field.text.trim())
            .where((value) => value.isNotEmpty)
            .join(', ');
    if (query.isEmpty) {
      setState(
        () => _locationNotice = 'Escribe tu domicilio para buscarlo.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
      _locationNotice = null;
    });
    try {
      final matches = await searchDeliveryAddressDetailed(query);
      if (!mounted) return;
      if (matches.isEmpty) {
        setState(
          () => _locationNotice =
              'Dirección no encontrada. Ajusta la búsqueda o usa el mapa.',
        );
        return;
      }
      final match = matches.length == 1
          ? matches.single
          : await chooseFromMatches(context, matches, (m) => m.label);
      if (match?.point case final point? when mounted) {
        setState(() {
          _point = point;
          _approximate = false;
          // Un resultado de búsqueda es una zona: se confirma en el mapa.
          _confirmedOnMap = false;
          _locationProblem = null;
        });
        _applySuggestion(match);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _locationNotice =
              'Búsqueda no disponible. Usa el mapa o escribe tu domicilio.',
        );
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) {
      AppToast.warning(context, 'Revisa los datos', _missingSummary());
      return;
    }
    final point = _point;
    if (point == null || (_approximate && !_confirmedOnMap)) {
      setState(
        () => _locationNotice = point == null
            ? 'Señala la entrada de tu domicilio en el mapa para guardar.'
            : 'Confirma la entrada exacta en el mapa: la ubicación es aproximada.',
      );
      await _chooseMap();
      return;
    }

    setState(() => _saving = true);
    try {
      final address = CustomerAddress(
        id: widget.existing?.id ?? 0,
        customerId: widget.existing?.customerId ?? 0,
        alias: _aliasCtrl.text,
        recipient: _recipientCtrl.text,
        phone: _phoneCtrl.text,
        street: _streetCtrl.text,
        exteriorNumber: _noNumber ? 'S/N' : _extCtrl.text,
        interiorNumber: _intCtrl.text.trim().isEmpty ? null : _intCtrl.text,
        neighborhood: _coloniaCtrl.text,
        municipality: _cityCtrl.text,
        stateName: _stateCtrl.text,
        postalCode: _cpCtrl.text,
        references: _refCtrl.text.trim().isEmpty ? null : _refCtrl.text,
        latitude: point.latitude,
        longitude: point.longitude,
        isDefault: _isDefault,
      );
      final saved = await ref
          .read(addressesProvider.notifier)
          .save(address, editingId: widget.existing?.id);
      if (!mounted) return;
      unawaited(HapticFeedback.mediumImpact());
      AppToast.success(context, 'Dirección guardada');
      Navigator.of(context).pop(saved.id);
    } on AppException catch (e) {
      if (mounted) AppToast.error(context, 'No se pudo guardar', e.message);
    } on StaleAddressSession {
      if (mounted) unawaited(Navigator.of(context).maybePop());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  List<String> get _missing => [
        if (_streetCtrl.text.trim().isEmpty) 'calle',
        if (!_noNumber && _extCtrl.text.trim().isEmpty) 'número exterior',
        if (_coloniaCtrl.text.trim().isEmpty) 'colonia',
        if (_cpCtrl.text.trim().isEmpty) 'código postal',
        if (_cityCtrl.text.trim().isEmpty) 'municipio',
        if (_stateCtrl.text.trim().isEmpty) 'estado',
      ];

  String _missingSummary() {
    final missing = _missing;
    return missing.isEmpty
        ? 'Completa los campos marcados.'
        : 'Falta: ${missing.join(', ')}.';
  }

  void _selectKind(AddressKind kind) {
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      final previous = _kind.label;
      _kind = kind;
      final alias = _aliasCtrl.text.trim();
      if (alias.isEmpty ||
          AddressKind.values.any((k) => k.label == alias) ||
          alias == previous) {
        _aliasCtrl.text = kind == AddressKind.other ? '' : kind.label;
      }
    });
  }

  Widget _field(
    AddressField? field,
    int order,
    Widget child,
  ) {
    if (field == null || !_autofilled.contains(field)) return child;
    return _AutofillReveal(
      key: ValueKey('$field-$_fillRevision'),
      order: order,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = OrderColors.accent(context);
    final missing = _detected == null ? const <String>[] : _missing;

    return Scaffold(
      backgroundColor: OrderColors.background(context),
      appBar: OrdersTopBar(
        title: widget.existing != null ? 'Editar dirección' : 'Nueva dirección',
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                V5Spacing.lg,
                V5Spacing.sm,
                V5Spacing.lg,
                V5Spacing.xxl + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                _LocationCard(
                  point: _point,
                  headline: _detected?.headline,
                  searchController: _searchCtrl,
                  searching: _searching,
                  locating: _locating,
                  justLocated: _justLocated,
                  onSearch: _busy ? null : _searchAddress,
                  onLocate: _busy ? null : _useLocation,
                  onAdjust: _busy ? null : _chooseMap,
                ),
                _LocationStatus(
                  problem: _locationProblem,
                  notice: _locationNotice,
                  detected: null,
                  onSettings: _openLocationSettings,
                ),
                if (missing.isNotEmpty) ...[
                  const SizedBox(height: V5Spacing.sm),
                  _InfoLine(
                    icon: LucideIcons.pencilLine,
                    text:
                        'Completa lo que no pudimos detectar: ${missing.join(', ')}.',
                  ),
                ],
                const SizedBox(height: V5Spacing.lg),
                const _SectionLabel('Domicilio'),
                _field(
                  AddressField.street,
                  0,
                  V5TextField(
                    controller: _streetCtrl,
                    label: 'Calle',
                    hint: 'Calle o vialidad',
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.streetAddressLine1],
                    validator: (v) =>
                        AppValidators.requiredField(v, label: 'Calle'),
                  ),
                ),
                const SizedBox(height: V5Spacing.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _field(
                        AddressField.exteriorNumber,
                        1,
                        V5TextField(
                          controller: _extCtrl,
                          label: 'Número exterior',
                          hint: _noNumber ? 'S/N' : 'Introduce el número',
                          enabled: !_noNumber,
                          textInputAction: TextInputAction.next,
                          validator: (v) => _noNumber
                              ? null
                              : AppValidators.requiredField(
                                  v,
                                  label: 'Número exterior',
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: V5Spacing.md),
                    Expanded(
                      child: V5TextField(
                        controller: _intCtrl,
                        label: 'Número interior',
                        hint: 'Opcional',
                        textInputAction: TextInputAction.next,
                        showValidState: false,
                      ),
                    ),
                  ],
                ),
                _CompactCheck(
                  value: _noNumber,
                  label: 'Mi domicilio no tiene número (S/N)',
                  onChanged: (v) => setState(() {
                    _noNumber = v;
                    if (v) _extCtrl.clear();
                  }),
                ),
                const SizedBox(height: V5Spacing.sm),
                _field(
                  AddressField.neighborhood,
                  2,
                  V5TextField(
                    controller: _coloniaCtrl,
                    label: 'Colonia',
                    hint: 'Colonia o barrio',
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    validator: (v) =>
                        AppValidators.requiredField(v, label: 'Colonia'),
                  ),
                ),
                const SizedBox(height: V5Spacing.md),
                _field(
                  AddressField.postalCode,
                  3,
                  V5TextField(
                    controller: _cpCtrl,
                    label: 'Código postal',
                    hint: '5 dígitos',
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.postalCode],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(5),
                    ],
                    validator: AppValidators.postalCode,
                  ),
                ),
                const SizedBox(height: V5Spacing.md),
                _field(
                  AddressField.municipality,
                  4,
                  V5TextField(
                    controller: _cityCtrl,
                    label: 'Municipio',
                    hint: 'Municipio',
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    validator: (v) =>
                        AppValidators.requiredField(v, label: 'Municipio'),
                  ),
                ),
                if (_locatedLocality case final locality?
                    when _cityCtrl.text.trim().isEmpty)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: ActionChip(
                        avatar:
                            Icon(LucideIcons.mapPin, size: 14, color: accent),
                        label: Text('Usar «$locality» como municipio'),
                        onPressed: () => setState(() {
                          _cityCtrl.text = locality;
                          _locatedLocality = null;
                        }),
                      ),
                    ),
                  ),
                const SizedBox(height: V5Spacing.md),
                _field(
                  AddressField.state,
                  5,
                  V5TextField(
                    controller: _stateCtrl,
                    label: 'Estado',
                    hint: 'Estado',
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    validator: (v) =>
                        AppValidators.requiredField(v, label: 'Estado'),
                  ),
                ),
                const SizedBox(height: V5Spacing.xl),
                const _SectionLabel('Quién recibe'),
                V5TextField(
                  controller: _recipientCtrl,
                  label: 'Nombre del destinatario',
                  hint: 'Nombre de quien recibe',
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.name],
                  validator: (v) =>
                      AppValidators.requiredField(v, label: 'Destinatario'),
                ),
                const SizedBox(height: V5Spacing.md),
                V5TextField(
                  controller: _phoneCtrl,
                  label: 'Teléfono',
                  hint: '10 dígitos',
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9 ()+-]')),
                    LengthLimitingTextInputFormatter(20),
                  ],
                  validator: AppValidators.addressPhone,
                ),
                const SizedBox(height: V5Spacing.md),
                V5TextField(
                  controller: _refCtrl,
                  label: 'Referencias',
                  hint: 'Entre calles, color de fachada… (opcional)',
                  textCapitalization: TextCapitalization.sentences,
                  showValidState: false,
                  inputFormatters: [LengthLimitingTextInputFormatter(500)],
                ),
                const SizedBox(height: V5Spacing.xl),
                const _SectionLabel('Guardar como'),
                _KindSelector(selected: _kind, onSelect: _selectKind),
                if (_kind == AddressKind.other) ...[
                  const SizedBox(height: V5Spacing.md),
                  V5TextField(
                    controller: _aliasCtrl,
                    label: 'Nombre del domicilio',
                    hint: 'Ej. Casa de mamá',
                    textCapitalization: TextCapitalization.sentences,
                    inputFormatters: [LengthLimitingTextInputFormatter(120)],
                    validator: (v) =>
                        AppValidators.requiredField(v, label: 'Alias'),
                  ),
                ],
                const SizedBox(height: V5Spacing.sm),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: V5Colors.burgundy,
                  title: Text(
                    'Establecer como dirección principal',
                    style: V5Typography.body.copyWith(
                      color: V5Colors.textPrimary(context),
                    ),
                  ),
                  value: _isDefault,
                  onChanged: (v) => setState(() => _isDefault = v),
                ),
                const SizedBox(height: V5Spacing.lg),
                V5PrimaryButton(
                  label: 'Guardar dirección',
                  isLoading: _saving,
                  onPressed: _locating || _searching ? null : _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Estilo cartográfico gratuito de OpenFreeMap con calles, nombres y
/// edificios. (Positron es casi blanco a zoom de calle.)
String openFreeMapStyle(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? 'https://tiles.openfreemap.org/styles/dark'
        : 'https://tiles.openfreemap.org/styles/liberty';

/// En Android el mapa debe dibujarse en un TextureView: la superficie
/// predeterminada (SurfaceView) no admite el recorte redondeado, las
/// transiciones ni los controles superpuestos y se veía en blanco.
const deliveryMapAndroidView =
    AndroidMapView(surface: AndroidMapSurface.textureView);

/// Mapa integrado del formulario: buscador y «Usar mi ubicación» flotan
/// sobre la cartografía; debajo, el punto de entrega con «Ajustar».
class _LocationCard extends StatefulWidget {
  const _LocationCard({
    required this.point,
    required this.headline,
    required this.searchController,
    required this.searching,
    required this.locating,
    required this.justLocated,
    required this.onSearch,
    required this.onLocate,
    required this.onAdjust,
  });

  final DeliveryPoint? point;
  final String? headline;
  final TextEditingController searchController;
  final bool searching;
  final bool locating;
  final bool justLocated;
  final VoidCallback? onSearch;
  final VoidCallback? onLocate;
  final VoidCallback? onAdjust;

  @override
  State<_LocationCard> createState() => _LocationCardState();
}

class _LocationCardState extends State<_LocationCard> {
  static const _fallback = LatLng(20.17, -90.13);
  static bool get _live =>
      !kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST');

  MapLibreMapController? _controller;
  Timer? _watchdog;
  bool _loaded = false;
  bool _failed = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _watch();
  }

  void _watch() {
    _watchdog?.cancel();
    if (!_live) return;
    _watchdog = Timer(const Duration(seconds: 15), () {
      if (mounted && !_loaded) setState(() => _failed = true);
    });
  }

  void _retry() {
    setState(() {
      _generation++;
      _failed = false;
      _loaded = false;
      _controller = null;
    });
    _watch();
  }

  @override
  void didUpdateWidget(covariant _LocationCard old) {
    super.didUpdateWidget(old);
    final p = widget.point;
    if (p != null &&
        (old.point?.latitude != p.latitude ||
            old.point?.longitude != p.longitude)) {
      unawaited(
        _controller?.animateCamera(
          CameraUpdate.newLatLngZoom(LatLng(p.latitude, p.longitude), 17),
          duration: V5Motion.reduceMotion(context)
              ? Duration.zero
              : const Duration(milliseconds: 900),
        ),
      );
    }
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.point;
    final accent = OrderColors.accent(context);
    final shadow = [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.12),
        blurRadius: 12,
        offset: const Offset(0, 4),
      ),
    ];

    Widget map;
    if (!_live) {
      map = const ColoredBox(color: Color(0xFFE8EDE6));
    } else if (_failed) {
      map = ColoredBox(
        color: const Color(0xFFF1ECE4),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.mapPinOff, color: accent),
              const SizedBox(height: 4),
              Text(
                'No pudimos cargar el mapa',
                style: V5Typography.caption.copyWith(
                  color: V5Colors.lightTextSecondary,
                ),
              ),
              TextButton(onPressed: _retry, child: const Text('Reintentar')),
            ],
          ),
        ),
      );
    } else {
      map = Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: MapLibreMap(
              key: ValueKey(_generation),
              androidView: deliveryMapAndroidView,
              styleString: openFreeMapStyle(context),
              initialCameraPosition: CameraPosition(
                target: p == null ? _fallback : LatLng(p.latitude, p.longitude),
                zoom: p == null ? 12.5 : 17,
              ),
              compassEnabled: false,
              rotateGesturesEnabled: false,
              scrollGesturesEnabled: false,
              tiltGesturesEnabled: false,
              zoomGesturesEnabled: false,
              doubleClickZoomEnabled: false,
              onMapCreated: (c) => _controller = c,
              onStyleLoadedCallback: () {
                _watchdog?.cancel();
                if (mounted) setState(() => _loaded = true);
              },
            ),
          ),
          // Estado de carga mientras llegan el estilo y los tiles.
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _loaded ? 0 : 1,
              duration: V5Motion.resolve(context, V5Motion.medium),
              child: const ColoredBox(
                color: Color(0xFFF1ECE4),
                child: Center(
                  child: SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: V5Colors.burgundy,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: OrderColors.surface(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: 250,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(child: map),
                  if (p != null)
                    IgnorePointer(
                      child: _DropPin(
                        key: ValueKey('${p.latitude},${p.longitude}'),
                      ),
                    )
                  else
                    const IgnorePointer(child: _DropPin(animate: false)),
                  Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: _FloatingSearch(
                      controller: widget.searchController,
                      searching: widget.searching,
                      onSubmit: widget.onSearch,
                      shadow: shadow,
                    ),
                  ),
                  Positioned(
                    bottom: 14,
                    child: _LocateCapsule(
                      locating: widget.locating,
                      done: widget.justLocated,
                      onPressed: widget.onLocate,
                      shadow: shadow,
                    ),
                  ),
                  if (_live)
                    const Positioned(
                      right: 8,
                      bottom: 4,
                      child: IgnorePointer(
                        child: Text(
                          '© OpenFreeMap © OpenStreetMap',
                          style: TextStyle(
                            fontSize: 8.5,
                            color: Color(0xFF6B6B6B),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          InkWell(
            borderRadius:
                const BorderRadius.vertical(bottom: Radius.circular(20)),
            onTap: widget.onAdjust,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
              child: Row(
                children: [
                  Icon(LucideIcons.mapPin, size: 18, color: accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Punto de entrega',
                          style: V5Typography.body.copyWith(
                            fontWeight: FontWeight.w700,
                            color: V5Colors.textPrimary(context),
                          ),
                        ),
                        Text(
                          widget.headline ??
                              (p == null
                                  ? 'Ubicación de tu domicilio'
                                  : 'Punto seleccionado en el mapa'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: V5Typography.caption.copyWith(
                            color: V5Colors.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    'Ajustar',
                    style: V5Typography.body.copyWith(
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Marcador central: cae y rebota levemente cuando cambia el punto.
class _DropPin extends StatelessWidget {
  const _DropPin({super.key, this.animate = true});
  final bool animate;

  @override
  Widget build(BuildContext context) {
    const pin = FractionalTranslation(
      translation: Offset(0, -0.45),
      child: Icon(Icons.location_on, size: 46, color: V5Colors.burgundy),
    );
    if (!animate || V5Motion.reduceMotion(context)) return pin;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutBack,
      builder: (_, t, child) => Transform.translate(
        offset: Offset(0, -26 * (1 - t)),
        child: Opacity(opacity: t.clamp(0, 1), child: child),
      ),
      child: pin,
    );
  }
}

class _FloatingSearch extends StatelessWidget {
  const _FloatingSearch({
    required this.controller,
    required this.searching,
    required this.onSubmit,
    required this.shadow,
  });
  final TextEditingController controller;
  final bool searching;
  final VoidCallback? onSubmit;
  final List<BoxShadow> shadow;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: shadow,
      ),
      child: TextField(
        controller: controller,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => onSubmit?.call(),
        style: V5Typography.body.copyWith(color: V5Colors.lightTextPrimary),
        decoration: InputDecoration(
          isDense: true,
          hintText: 'Buscar dirección',
          hintStyle: V5Typography.body.copyWith(color: V5Colors.lightTextMuted),
          prefixIcon: const Icon(
            LucideIcons.search,
            size: 18,
            color: V5Colors.lightTextSecondary,
          ),
          suffixIcon: searching
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : IconButton(
                  tooltip: 'Buscar domicilio escrito',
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
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }
}

class _LocateCapsule extends StatelessWidget {
  const _LocateCapsule({
    required this.locating,
    required this.done,
    required this.onPressed,
    required this.shadow,
  });
  final bool locating;
  final bool done;
  final VoidCallback? onPressed;
  final List<BoxShadow> shadow;

  @override
  Widget build(BuildContext context) {
    final Widget content;
    if (done && !locating) {
      content = const Row(
        key: ValueKey('done'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.circleCheck, size: 17, color: OrderColors.success),
          SizedBox(width: 8),
          Text(
            'Ubicación obtenida',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: OrderColors.success,
            ),
          ),
        ],
      );
    } else {
      content = Row(
        key: ValueKey(locating),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (locating)
            const _Pulse(color: V5Colors.burgundy)
          else
            const Icon(
              LucideIcons.locateFixed,
              size: 17,
              color: V5Colors.burgundy,
            ),
          const SizedBox(width: 8),
          Text(
            locating ? 'Buscando ubicación…' : 'Usar mi ubicación',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: V5Colors.burgundy,
            ),
          ),
        ],
      );
    }
    return V5Pressable(
      enabled: onPressed != null,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(999),
          boxShadow: shadow,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              child: AnimatedSwitcher(
                duration: V5Motion.resolve(context, V5Motion.fast),
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: ScaleTransition(
                    scale: Tween(begin: 0.92, end: 1.0).animate(a),
                    child: child,
                  ),
                ),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Indicador de búsqueda GPS: un anillo que se expande con suavidad.
class _Pulse extends StatefulWidget {
  const _Pulse({this.color = Colors.white});
  final Color color;
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (V5Motion.reduceMotion(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: 20,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 8 + 12 * _c.value,
                height: 8 + 12 * _c.value,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.color.withValues(alpha: 1 - _c.value),
                    width: 1.5,
                  ),
                ),
              ),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color,
                ),
              ),
            ],
          ),
        ),
      );
}

class _LocationStatus extends StatelessWidget {
  const _LocationStatus({
    required this.problem,
    required this.notice,
    required this.detected,
    required this.onSettings,
  });
  final String? problem;
  final String? notice;
  final String? detected;
  final ValueChanged<String> onSettings;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      if (detected case final label?)
        _DetectedBadge(key: ValueKey(label), label: label),
      if (problem case final code?) ...[
        _InfoLine(
          icon: LucideIcons.mapPinOff,
          color: OrderColors.warning,
          text: switch (code) {
            'disabled' ||
            'denied' ||
            'permanent' =>
              'Ubicación desactivada. Escribe tu domicilio manualmente o elige un punto en el mapa.',
            'timeout' =>
              'No encontramos señal a tiempo. Puedes reintentar o señalar tu domicilio en el mapa.',
            _ =>
              'Ubicación no disponible. Puedes ingresar tu domicilio manualmente.',
          },
        ),
        if (code == 'disabled' || code == 'permanent')
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => onSettings(code),
              child: const Text('Abrir configuración'),
            ),
          ),
      ],
      if (notice case final text?)
        _InfoLine(icon: LucideIcons.info, text: text),
    ];
    return AnimatedSize(
      duration: V5Motion.atLeastFrame(V5Motion.resolve(context, V5Motion.fast)),
      alignment: Alignment.topCenter,
      child: Semantics(
        liveRegion: true,
        child: Padding(
          padding: EdgeInsets.only(top: children.isEmpty ? 0 : V5Spacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _DetectedBadge extends StatelessWidget {
  const _DetectedBadge({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: V5Motion.resolve(context, V5Motion.medium),
      curve: Curves.easeOutBack,
      builder: (_, t, child) => Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.scale(
          scale: 0.9 + 0.1 * t,
          alignment: Alignment.centerLeft,
          child: child,
        ),
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.circleCheck,
            size: 15,
            color: OrderColors.success,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: V5Typography.caption.copyWith(
              color: OrderColors.success,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text, this.color});
  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tone = color ?? V5Colors.textSecondary(context);
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 15, color: tone),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: V5Typography.caption.copyWith(
                color: color ?? V5Colors.textSecondary(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: V5Spacing.sm),
        child: Semantics(
          header: true,
          child: Text(
            text,
            style: V5Typography.body.copyWith(
              fontWeight: FontWeight.w700,
              color: V5Colors.textPrimary(context),
            ),
          ),
        ),
      );
}

class _CompactCheck extends StatelessWidget {
  const _CompactCheck({
    required this.value,
    required this.label,
    required this.onChanged,
  });
  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Checkbox(
                value: value,
                activeColor: V5Colors.burgundy,
                visualDensity: VisualDensity.compact,
                onChanged: (v) => onChanged(v == true),
              ),
              Expanded(
                child: Text(
                  label,
                  style: V5Typography.caption.copyWith(
                    color: V5Colors.textSecondary(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

class _KindSelector extends StatelessWidget {
  const _KindSelector({required this.selected, required this.onSelect});
  final AddressKind selected;
  final ValueChanged<AddressKind> onSelect;

  @override
  Widget build(BuildContext context) {
    final accent = OrderColors.accent(context);
    return Row(
      children: [
        for (final kind in AddressKind.values) ...[
          Expanded(
            child: Semantics(
              selected: kind == selected,
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => onSelect(kind),
                child: AnimatedContainer(
                  duration: V5Motion.resolve(context, V5Motion.fast),
                  curve: V5Motion.standard,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: kind == selected
                        ? accent.withValues(alpha: 0.08)
                        : OrderColors.surface(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color:
                          kind == selected ? accent : V5Colors.border(context),
                      width: kind == selected ? 1.4 : 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(addressKindIcon(kind), size: 18, color: accent),
                      const SizedBox(height: 4),
                      Text(
                        kind.label,
                        style: V5Typography.caption.copyWith(
                          fontWeight: FontWeight.w600,
                          color: V5Colors.textPrimary(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (kind != AddressKind.values.last)
            const SizedBox(width: V5Spacing.sm),
        ],
      ],
    );
  }
}

IconData addressKindIcon(AddressKind kind) => switch (kind) {
      AddressKind.home => LucideIcons.house,
      AddressKind.work => LucideIcons.briefcaseBusiness,
      AddressKind.other => LucideIcons.mapPin,
    };

/// Aparición progresiva de un campo autocompletado: entra con un leve
/// desplazamiento y conserva un acento verde breve.
class _AutofillReveal extends StatelessWidget {
  const _AutofillReveal({super.key, required this.order, required this.child});
  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (V5Motion.reduceMotion(context)) return child;
    final total = 220 + order * 60;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(
        (order * 60) / total,
        1,
        curve: V5Motion.decelerate,
      ),
      builder: (_, t, child) => Opacity(
        opacity: 0.35 + 0.65 * t,
        child: Transform.translate(
          offset: Offset(0, 6 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
