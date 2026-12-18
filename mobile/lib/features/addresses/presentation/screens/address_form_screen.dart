import 'delivery_map.dart';
import '../../../../app/localization/commerce_localizations.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../../shared/widgets/inputs/app_inputs.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../../data/delivery_location.dart';
import '../../domain/entities/customer_address.dart';
import '../../domain/entities/delivery_point.dart';
import '../providers/addresses_provider.dart';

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
  late final TextEditingController _pointCtrl;
  bool _isDefault = false;
  bool _saving = false;
  bool _locating = false;
  String? _locationProblem;
  String? _locationNotice;

  Future<void> _useLocation() async {
    setState(() {
      _locating = true;
      _locationProblem = null;
      _locationNotice = null;
    });
    final original = _pointCtrl.text;
    try {
      final result = await DeliveryLocation.locate();
      if (!mounted || _pointCtrl.text != original) return;
      final point = result.point;
      _pointCtrl.text =
          '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
      setState(
        () => _locationNotice = result.approximate
            ? 'Ubicación aproximada. Revisa el punto antes de guardar.'
            : 'Punto obtenido. Completa los datos del domicilio.',
      );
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

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _aliasCtrl = TextEditingController(text: e?.alias ?? '');
    _recipientCtrl = TextEditingController(text: e?.recipient ?? '');
    _phoneCtrl = TextEditingController(text: e?.phone ?? '');
    _streetCtrl = TextEditingController(text: e?.street ?? '');
    _extCtrl = TextEditingController(text: e?.exteriorNumber ?? '');
    _intCtrl = TextEditingController(text: e?.interiorNumber ?? '');
    _coloniaCtrl = TextEditingController(text: e?.neighborhood ?? '');
    _cityCtrl = TextEditingController(text: e?.municipality ?? '');
    _stateCtrl = TextEditingController(text: e?.stateName ?? '');
    _cpCtrl = TextEditingController(text: e?.postalCode ?? '');
    _refCtrl = TextEditingController(text: e?.references ?? '');
    _pointCtrl = TextEditingController(
      text: e == null ? '' : '${e.latitude}, ${e.longitude}',
    );
    _isDefault = e?.isDefault ?? false;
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
      _pointCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _chooseMap() async {
    final point = await Navigator.push<DeliveryPoint>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            DeliveryMap(initial: DeliveryPoint.parse(_pointCtrl.text)),
      ),
    );
    if (!mounted || point == null) return;
    setState(() {
      _pointCtrl.text = '${point.latitude},${point.longitude}';
      _locationProblem = null;
      _locationNotice = 'Punto de entrega confirmado.';
    });
  }

  Future<void> _searchEnteredAddress() async {
    if (_locating) return;
    if (_streetCtrl.text.trim().isEmpty) {
      setState(
        () => _locationNotice = 'Escribe la calle para buscar el domicilio.',
      );
      return;
    }
    final query = [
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
    setState(() => _locating = true);
    try {
      final matches = await searchDeliveryAddress(query);
      if (!mounted) return;
      if (matches.isEmpty) {
        setState(
          () => _locationNotice =
              'Dirección no encontrada. Ajusta los datos o elige en el mapa.',
        );
        return;
      }
      final match = await chooseAddressMatch(context, matches);
      if (match != null && mounted) {
        setState(() {
          _pointCtrl.text = '${match.point.latitude},${match.point.longitude}';
          _locationProblem = null;
          _locationNotice = 'Punto confirmado · ${match.label}';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _locationNotice =
              'Búsqueda no disponible. Elige en el mapa o usa una dirección guardada.',
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final point = DeliveryPoint.parse(_pointCtrl.text);
    if (point == null) {
      setState(
        () => _locationNotice =
            'Confirma el domicilio encontrado o elige el punto en el mapa.',
      );
      await _searchEnteredAddress();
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
        exteriorNumber: _extCtrl.text,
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
      AppToast.success(context, 'Dirección guardada');
      Navigator.of(context).pop(saved.id);
    } on AppException catch (e) {
      if (mounted) AppToast.error(context, 'No se pudo guardar', e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppHeader(
        title:
            widget.existing != null ? 'Editar dirección' : 'Agregar dirección',
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                AppTextField(
                  controller: _aliasCtrl,
                  label: 'Etiqueta',
                  hint: 'Ej. Casa, Oficina',
                  validator: (v) =>
                      AppValidators.requiredField(v, label: 'Alias'),
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: _recipientCtrl,
                  label: 'Destinatario',
                  hint: 'Nombre de quien recibe',
                  validator: (v) =>
                      AppValidators.requiredField(v, label: 'Destinatario'),
                ),
                const SizedBox(height: AppSpacing.md),
                AppPhoneField(
                  controller: _phoneCtrl,
                  label: 'Teléfono de contacto',
                  validator: AppValidators.addressPhone,
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: _streetCtrl,
                  label: 'Calle',
                  validator: (v) =>
                      AppValidators.requiredField(v, label: 'Calle'),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _extCtrl,
                        label: 'Número exterior',
                        validator: (v) => AppValidators.requiredField(
                          v,
                          label: 'Número exterior',
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: AppTextField(
                        controller: _intCtrl,
                        label: 'Interior (opcional)',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: _coloniaCtrl,
                  label: 'Colonia',
                  validator: (v) =>
                      AppValidators.requiredField(v, label: 'Colonia'),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _cityCtrl,
                        label: 'Municipio / Ciudad',
                        validator: (v) =>
                            AppValidators.requiredField(v, label: 'Municipio'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: AppTextField(
                        controller: _cpCtrl,
                        label: 'Código postal',
                        keyboardType: TextInputType.number,
                        maxLength: 5,
                        validator: AppValidators.postalCode,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: _stateCtrl,
                  label: 'Estado',
                  validator: (v) =>
                      AppValidators.requiredField(v, label: 'Estado'),
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: _refCtrl,
                  label: 'Referencias (opcional)',
                  maxLines: 2,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Punto de entrega',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton.icon(
                  onPressed: _locating || _saving ? null : _useLocation,
                  icon: const Icon(Icons.my_location_outlined),
                  label: Text(
                    _locating
                        ? 'Buscando ubicación…'
                        : context.commerceText.useLocation,
                  ),
                ),
                if (_locationProblem case final problem?) ...[
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      switch (problem) {
                        'disabled' ||
                        'denied' ||
                        'permanent' =>
                          'Ubicación desactivada. Escribe tu domicilio manualmente o elige un punto en el mapa.',
                        'timeout' =>
                          'No encontramos señal a tiempo. Puedes reintentar o escribir tu domicilio y elegir el punto en el mapa.',
                        _ =>
                          'Ubicación no disponible. Puedes ingresar tu domicilio manualmente.',
                      },
                    ),
                  ),
                  if (problem == 'disabled' || problem == 'permanent')
                    TextButton(
                      onPressed: () => _openLocationSettings(problem),
                      child: const Text('Abrir configuración'),
                    ),
                ],
                if (_locationNotice case final notice?)
                  Semantics(liveRegion: true, child: Text(notice)),
                OutlinedButton.icon(
                  onPressed: _saving || _locating ? null : _chooseMap,
                  icon: const Icon(Icons.map_outlined),
                  label: Text(
                    _pointCtrl.text.isEmpty
                        ? 'Elegir en el mapa'
                        : 'Ajustar en el mapa',
                  ),
                ),
                TextButton.icon(
                  onPressed:
                      _saving || _locating ? null : _searchEnteredAddress,
                  icon: const Icon(Icons.search),
                  label: const Text('Buscar domicilio escrito'),
                ),
                const SizedBox(height: AppSpacing.sm),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Establecer como dirección principal'),
                  value: _isDefault,
                  onChanged: (v) => setState(() => _isDefault = v),
                ),
                const SizedBox(height: AppSpacing.xl),
                AppPrimaryButton(
                  label: context.commerceText.saveAddress,
                  isLoading: _saving,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
