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
                _LocateButton(
                  locating: _locating,
                  onPressed: _busy ? null : _useLocation,
                ),
                const SizedBox(height: V5Spacing.md),
                _SearchBox(
                  controller: _searchCtrl,
                  searching: _searching,
                  onSubmit: _busy ? null : _searchAddress,
                ),
                const SizedBox(height: V5Spacing.md),
                _MapPreview(
                  point: _point,
                  onAdjust: _busy ? null : _chooseMap,
                ),
                _LocationStatus(
                  problem: _locationProblem,
                  notice: _locationNotice,
                  detected: _point != null && _locationProblem == null
                      ? (_approximate && !_confirmedOnMap
                          ? null
                          : _confirmedOnMap
                              ? 'Ubicación confirmada'
                              : 'Ubicación detectada')
                      : null,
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

class _LocateButton extends StatelessWidget {
  const _LocateButton({required this.locating, required this.onPressed});
  final bool locating;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return V5Pressable(
      enabled: onPressed != null,
      child: SizedBox(
        height: 54,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: V5Colors.burgundy,
            foregroundColor: Colors.white,
            disabledBackgroundColor: V5Colors.burgundy.withValues(alpha: 0.7),
            disabledForegroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: AnimatedSwitcher(
            duration: V5Motion.resolve(context, V5Motion.fast),
            child: locating
                ? const Row(
                    key: ValueKey('locating'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _Pulse(),
                      SizedBox(width: 10),
                      Text('Buscando ubicación…'),
                    ],
                  )
                : const Row(
                    key: ValueKey('idle'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.locateFixed, size: 18),
                      SizedBox(width: 8),
                      Text(
                        'Usar mi ubicación',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Indicador de búsqueda GPS: un anillo que se expande con suavidad.
class _Pulse extends StatefulWidget {
  const _Pulse();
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
                    color: Colors.white.withValues(alpha: 1 - _c.value),
                    width: 1.5,
                  ),
                ),
              ),
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({
    required this.controller,
    required this.searching,
    required this.onSubmit,
  });
  final TextEditingController controller;
  final bool searching;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrderColors.surface(context),
      borderRadius: BorderRadius.circular(16),
      child: TextField(
        controller: controller,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => onSubmit?.call(),
        style: V5Typography.body.copyWith(color: V5Colors.textPrimary(context)),
        decoration: InputDecoration(
          hintText: 'Buscar domicilio',
          hintStyle: V5Typography.body.copyWith(
            color: V5Colors.textMuted(context),
          ),
          prefixIcon: Icon(
            LucideIcons.search,
            size: 18,
            color: V5Colors.textSecondary(context),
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
                  tooltip: 'Buscar domicilio escrito',
                  onPressed: onSubmit,
                  icon: Icon(
                    LucideIcons.arrowRight,
                    size: 18,
                    color: OrderColors.accent(context),
                  ),
                ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          filled: true,
          fillColor: OrderColors.surface(context),
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }
}

/// Vista previa compacta del punto. Usa MapLibre en el dispositivo y una
/// representación esquemática en pruebas (sin vistas de plataforma).
class _MapPreview extends StatelessWidget {
  const _MapPreview({required this.point, required this.onAdjust});
  final DeliveryPoint? point;
  final VoidCallback? onAdjust;

  static bool get _live =>
      !kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST');

  @override
  Widget build(BuildContext context) {
    final p = point;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Material(
        color: OrderColors.surface(context),
        child: InkWell(
          onTap: onAdjust,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 150,
                child: AnimatedSwitcher(
                  duration: V5Motion.resolve(context, V5Motion.medium),
                  child: p == null
                      ? const _EmptyPreview(key: ValueKey('empty'))
                      : Stack(
                          key: ValueKey('${p.latitude},${p.longitude}'),
                          alignment: Alignment.center,
                          children: [
                            Positioned.fill(
                              child: _live
                                  ? IgnorePointer(
                                      child: MapLibreMap(
                                        styleString:
                                            'https://tiles.openfreemap.org/styles/${dark ? 'dark' : 'positron'}',
                                        initialCameraPosition: CameraPosition(
                                          target:
                                              LatLng(p.latitude, p.longitude),
                                          zoom: 16.5,
                                        ),
                                        compassEnabled: false,
                                        rotateGesturesEnabled: false,
                                        scrollGesturesEnabled: false,
                                        tiltGesturesEnabled: false,
                                        zoomGesturesEnabled: false,
                                      ),
                                    )
                                  : const ColoredBox(color: Color(0xFFE8EDE6)),
                            ),
                            const FractionalTranslation(
                              translation: Offset(0, -0.4),
                              child: Icon(
                                Icons.location_on,
                                size: 40,
                                color: V5Colors.burgundy,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      LucideIcons.move,
                      size: 15,
                      color: OrderColors.accent(context),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      p == null ? 'Elegir en el mapa' : 'Ajustar ubicación',
                      style: V5Typography.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: V5Colors.textPrimary(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyPreview extends StatelessWidget {
  const _EmptyPreview({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: V5Colors.burgundy.withValues(alpha: 0.05),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.mapPinned,
                size: 30,
                color: OrderColors.accent(context).withValues(alpha: 0.75),
              ),
              const SizedBox(height: 6),
              Text(
                'Aún no hay un punto de entrega',
                style: V5Typography.caption.copyWith(
                  color: V5Colors.textSecondary(context),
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
