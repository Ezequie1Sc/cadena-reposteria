import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:uuid/uuid.dart';

import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/entities/order_tracking.dart';
import '../../domain/sat_catalogs.dart';
import '../providers/orders_provider.dart';
import '../widgets/orders_ui.dart';

class InvoiceRequestScreen extends ConsumerStatefulWidget {
  const InvoiceRequestScreen({
    super.key,
    required this.billing,
    required this.orderId,
    required this.accountId,
    this.total,
  });

  final BillingInfo billing;
  final int orderId;
  final int accountId;

  /// Importe histórico del pedido (solo informativo).
  final Money? total;

  @override
  ConsumerState<InvoiceRequestScreen> createState() => _InvoiceRequestState();
}

class _InvoiceRequestState extends ConsumerState<InvoiceRequestScreen> {
  static final _rfcPhysical = RegExp(r'^[A-ZÑ&]{4}[0-9]{6}[A-Z0-9]{3}$');
  static final _rfcMoral = RegExp(r'^[A-ZÑ&]{3}[0-9]{6}[A-Z0-9]{3}$');

  final _form = GlobalKey<FormState>();
  final _fields = {
    for (final key in [
      'rfc',
      'razon_social',
      'regimen_fiscal',
      'direccion_fiscal',
      'codigo_postal_fiscal',
      'uso_cfdi',
      'email_fiscal',
    ])
      key: TextEditingController(),
  };
  String _type = 'FISICA';
  String? _error;
  bool _busy = false;
  Map<String, String>? _last;
  String? _key;

  @override
  void initState() {
    super.initState();
    _fields['email_fiscal']!.text = ref.read(authProvider).profile?.email ?? '';
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  void _setType(String type) {
    if (_busy || type == _type) return;
    setState(() {
      _type = type;
      // Las claves que no aplican al nuevo tipo de persona se descartan.
      for (final (key, options) in [
        ('regimen_fiscal', SatCatalogs.regimesFor(type)),
        ('uso_cfdi', SatCatalogs.usesFor(type)),
      ]) {
        final current = _fields[key]!.text;
        if (current.isNotEmpty && SatCatalogs.find(options, current) == null) {
          _fields[key]!.clear();
        }
      }
    });
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    final data = {
      'tipo_persona': _type,
      for (final field in _fields.entries) field.key: field.value.text.trim(),
    };
    for (final key in ['rfc', 'uso_cfdi']) {
      data[key] = data[key]!.toUpperCase();
    }
    if (!mapEquals(_last, data)) {
      _last = data;
      _key = const Uuid().v4(); // Solo para el encabezado de idempotencia.
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(ordersRepositoryProvider)
          .requestInvoice(widget.billing, data, _key!);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AppException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 409 ||
          e.isRetryable ||
          e.type == AppErrorType.ambiguousCommercial) {
        try {
          final fresh = await ref
              .read(ordersRepositoryProvider)
              .getOrderTracking(widget.orderId);
          if (!mounted) return;
          if (fresh.billing?.saleId == widget.billing.saleId &&
              fresh.billing?.customerId == widget.billing.customerId &&
              fresh.billing?.status != null) {
            Navigator.of(context).pop(true);
            return;
          }
        } on Exception {
          // Al reintentar con los mismos datos se conserva la clave original.
        }
      }
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Revisa el estado del pedido antes de reintentar.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _required(String? value, int min, String message) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return message;
    if (text.length < min) return 'Escribe al menos $min caracteres.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authProvider).profile;
    final personal = _type == 'FISICA';
    final sameAccount = profile?.id == widget.accountId &&
        (profile?.customerId == null ||
            profile?.customerId == widget.billing.customerId);
    final muted = V5Colors.textSecondary(context);
    final upper = TextInputFormatter.withFunction(
      (oldValue, newValue) =>
          newValue.copyWith(text: newValue.text.toUpperCase()),
    );

    return Scaffold(
      backgroundColor: OrderColors.background(context),
      appBar: const OrdersTopBar(title: 'Solicitar factura'),
      body: !sameAccount
          ? const Center(
              child: Text('Vuelve a abrir el pedido desde tu cuenta.'),
            )
          : SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  V5Spacing.lg,
                  V5Spacing.xs,
                  V5Spacing.lg,
                  V5Spacing.xl,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 540),
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.total != null) ...[
                            _AmountCard(total: widget.total!),
                            const SizedBox(height: V5Spacing.xl),
                          ],
                          const OrderSectionHeading('Datos fiscales'),
                          const SizedBox(height: 4),
                          Text(
                            'Ingresa tus datos tal como aparecen en tu '
                            'constancia de situación fiscal.',
                            style: V5Typography.caption.copyWith(color: muted),
                          ),
                          const SizedBox(height: V5Spacing.md),
                          _PersonTypeSelector(
                            value: _type,
                            enabled: !_busy,
                            onChanged: _setType,
                          ),
                          const SizedBox(height: V5Spacing.lg),
                          V5TextField(
                            key: ValueKey('rfc-$_type'),
                            controller: _fields['rfc']!,
                            label: 'RFC',
                            hint: personal ? '13 caracteres' : '12 caracteres',
                            enabled: !_busy,
                            dense: true,
                            textCapitalization: TextCapitalization.characters,
                            inputFormatters: [
                              upper,
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[A-Za-zÑñ&0-9]'),
                              ),
                              LengthLimitingTextInputFormatter(
                                personal ? 13 : 12,
                              ),
                            ],
                            validator: (v) {
                              final text = (v ?? '').trim().toUpperCase();
                              if (text.isEmpty) return 'Escribe tu RFC.';
                              final ok = (personal ? _rfcPhysical : _rfcMoral)
                                  .hasMatch(text);
                              return ok
                                  ? null
                                  : personal
                                      ? 'El RFC de persona física tiene 13 '
                                          'caracteres.'
                                      : 'El RFC de persona moral tiene 12 '
                                          'caracteres.';
                            },
                          ),
                          const SizedBox(height: V5Spacing.md),
                          V5TextField(
                            controller: _fields['razon_social']!,
                            label:
                                personal ? 'Nombre completo' : 'Razón social',
                            hint: personal
                                ? 'Nombre fiscal registrado'
                                : 'Razón social registrada',
                            enabled: !_busy,
                            dense: true,
                            textCapitalization: TextCapitalization.words,
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(255),
                            ],
                            validator: (v) => _required(
                              v,
                              3,
                              personal
                                  ? 'Escribe tu nombre completo.'
                                  : 'Escribe la razón social.',
                            ),
                          ),
                          const SizedBox(height: V5Spacing.md),
                          SatCodeField(
                            key: ValueKey('regimen-$_type'),
                            controller: _fields['regimen_fiscal']!,
                            label: 'Régimen fiscal',
                            hint: 'Seleccionar régimen',
                            options: SatCatalogs.regimesFor(_type),
                            enabled: !_busy,
                            emptyMessage: 'Selecciona tu régimen fiscal.',
                          ),
                          const SizedBox(height: V5Spacing.md),
                          V5TextField(
                            controller: _fields['codigo_postal_fiscal']!,
                            label: 'Código postal fiscal',
                            hint: '00000',
                            enabled: !_busy,
                            dense: true,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(5),
                            ],
                            validator: (v) =>
                                RegExp(r'^[0-9]{5}$').hasMatch(v?.trim() ?? '')
                                    ? null
                                    : 'El código postal tiene 5 dígitos.',
                          ),
                          const SizedBox(height: V5Spacing.md),
                          V5TextField(
                            controller: _fields['direccion_fiscal']!,
                            label: 'Dirección fiscal',
                            hint: 'Dirección registrada',
                            enabled: !_busy,
                            dense: true,
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(500),
                            ],
                            validator: (v) => _required(
                              v,
                              5,
                              'Escribe tu dirección fiscal.',
                            ),
                          ),
                          const SizedBox(height: V5Spacing.md),
                          SatCodeField(
                            key: ValueKey('uso-$_type'),
                            controller: _fields['uso_cfdi']!,
                            label: 'Uso de CFDI',
                            hint: 'Seleccionar uso de CFDI',
                            options: SatCatalogs.usesFor(_type),
                            enabled: !_busy,
                            emptyMessage: 'Selecciona el uso de CFDI.',
                          ),
                          const SizedBox(height: V5Spacing.lg),
                          Divider(color: V5Colors.border(context), height: 1),
                          const SizedBox(height: V5Spacing.lg),
                          const OrderSectionHeading('Entrega de factura'),
                          const SizedBox(height: V5Spacing.md),
                          V5TextField(
                            controller: _fields['email_fiscal']!,
                            label: 'Correo electrónico',
                            hint: 'correo@ejemplo.com',
                            enabled: !_busy,
                            dense: true,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(254),
                            ],
                            validator: (v) =>
                                AppValidators.email(v?.trim() ?? ''),
                          ),
                          const SizedBox(height: V5Spacing.sm),
                          Row(
                            children: [
                              Icon(LucideIcons.mail, size: 14, color: muted),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Te avisaremos cuando tu factura esté '
                                  'disponible.',
                                  style: V5Typography.caption.copyWith(
                                    color: muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: V5Spacing.md),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                _error!,
                                style: V5Typography.caption.copyWith(
                                  color: OrderColors.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: V5Spacing.lg),
                          AppPrimaryButton(
                            label: 'Enviar solicitud',
                            isLoading: _busy,
                            onPressed: _busy ? null : _submit,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class OrderSectionHeading extends StatelessWidget {
  const OrderSectionHeading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(
          text,
          style: V5Typography.body.copyWith(
            color: V5Colors.textPrimary(context),
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
}

class _AmountCard extends StatelessWidget {
  const _AmountCard({required this.total});

  final Money total;

  @override
  Widget build(BuildContext context) {
    final accent = OrderColors.accent(context);
    return OrderSurface(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(LucideIcons.receiptText, size: 20, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Importe de tu compra',
                  style: V5Typography.caption.copyWith(
                    color: V5Colors.textSecondary(context),
                  ),
                ),
                PriceText(
                  money: total,
                  style: V5Typography.body.copyWith(
                    color: accent,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PersonTypeSelector extends StatelessWidget {
  const _PersonTypeSelector({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final String value;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final duration =
        V5Motion.resolve(context, const Duration(milliseconds: 220));
    Widget option(String type, String label) {
      final selected = value == type;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? () => onChanged(type) : null,
            child: AnimatedContainer(
              duration: duration,
              curve: V5Motion.standard,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? OrderColors.surface(context)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                label,
                style: V5Typography.body.copyWith(
                  fontSize: 13.5,
                  color: selected
                      ? V5Colors.textPrimary(context)
                      : V5Colors.textSecondary(context),
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: V5Colors.inputFill(context),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          option('FISICA', 'Persona física'),
          option('MORAL', 'Persona moral'),
        ],
      ),
    );
  }
}

/// Selector de una clave del SAT (clave y descripción) con el estilo de los
/// campos V5. Guarda solo la clave en [controller], como espera el backend.
class SatCodeField extends StatelessWidget {
  const SatCodeField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    required this.options,
    required this.emptyMessage,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final List<SatOption> options;
  final String emptyMessage;
  final bool enabled;

  Future<SatOption?> _pick(BuildContext context) {
    return showModalBottomSheet<SatOption>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: OrderColors.surface(context),
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheet).height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  label,
                  style: V5Typography.body.copyWith(
                    color: V5Colors.textPrimary(sheet),
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: options.length,
                  itemBuilder: (_, i) {
                    final option = options[i];
                    final selected = option.code == controller.text;
                    return ListTile(
                      selected: selected,
                      selectedColor: OrderColors.accent(sheet),
                      leading: SizedBox(
                        width: 44,
                        child: Text(
                          option.code,
                          style: V5Typography.body.copyWith(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            color: OrderColors.accent(sheet),
                          ),
                        ),
                      ),
                      title: Text(
                        option.description,
                        style: V5Typography.body.copyWith(
                          fontSize: 14,
                          color: V5Colors.textPrimary(sheet),
                        ),
                      ),
                      trailing: selected
                          ? Icon(
                              LucideIcons.check,
                              size: 18,
                              color: OrderColors.accent(sheet),
                            )
                          : null,
                      onTap: () => Navigator.of(sheet).pop(option),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      initialValue: controller.text,
      validator: (_) => SatCatalogs.find(options, controller.text) == null
          ? emptyMessage
          : null,
      builder: (state) {
        final selected = SatCatalogs.find(options, controller.text);
        final hasError = state.hasError;
        final borderColor = hasError
            ? OrderColors.error
            : selected != null
                ? OrderColors.success
                : V5Colors.border(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: V5Typography.fieldLabel.copyWith(
                color: V5Colors.textPrimary(context),
              ),
            ),
            const SizedBox(height: V5Spacing.sm),
            Semantics(
              button: true,
              label: '$label: ${selected?.label ?? hint}',
              excludeSemantics: true,
              child: Material(
                color: V5Colors.inputFill(context),
                shape: RoundedRectangleBorder(
                  borderRadius: V5Radius.borderInput,
                  side: BorderSide(color: borderColor, width: 1.2),
                ),
                child: InkWell(
                  borderRadius: V5Radius.borderInput,
                  onTap: !enabled
                      ? null
                      : () async {
                          final picked = await _pick(context);
                          if (picked == null) return;
                          controller.text = picked.code;
                          state.didChange(picked.code);
                          state.validate();
                        },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: V5Spacing.lg,
                      vertical: 13,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            selected?.label ?? hint,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: V5Typography.body.copyWith(
                              color: selected == null
                                  ? V5Colors.textMuted(context)
                                  : V5Colors.textPrimary(context),
                            ),
                          ),
                        ),
                        Icon(
                          LucideIcons.chevronDown,
                          size: 18,
                          color: V5Colors.textSecondary(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (hasError) ...[
              const SizedBox(height: 6),
              Text(
                state.errorText!,
                style: V5Typography.caption.copyWith(color: OrderColors.error),
              ),
            ],
          ],
        );
      },
    );
  }
}
