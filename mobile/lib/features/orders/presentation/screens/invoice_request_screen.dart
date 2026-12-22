import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/inputs/app_inputs.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/entities/order_tracking.dart';
import '../providers/orders_provider.dart';

class InvoiceRequestScreen extends ConsumerStatefulWidget {
  const InvoiceRequestScreen({
    super.key,
    required this.billing,
    required this.orderId,
    required this.accountId,
  });

  final BillingInfo billing;
  final int orderId;
  final int accountId;

  @override
  ConsumerState<InvoiceRequestScreen> createState() => _InvoiceRequestState();
}

class _InvoiceRequestState extends ConsumerState<InvoiceRequestScreen> {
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

  Widget _field(
    String key,
    String label,
    int limit, {
    int min = 1,
    String? hint,
    String? pattern,
    TextInputType? keyboard,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppTextField(
        controller: _fields[key]!,
        label: label,
        enabled: !_busy,
        hint: hint,
        keyboardType: keyboard,
        maxLength: limit,
        validator: (value) {
          final text = value?.trim() ?? '';
          if (key == 'email_fiscal') return AppValidators.email(text);
          if (text.length < min) return 'Escribe al menos $min caracteres.';
          if (pattern != null &&
              !RegExp(pattern).hasMatch(text.toUpperCase())) {
            return 'Comprueba el formato de este campo.';
          }
          return null;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authProvider).profile;
    final personal = _type == 'FISICA';
    final sameAccount = profile?.id == widget.accountId &&
        (profile?.customerId == null ||
            profile?.customerId == widget.billing.customerId);
    return Scaffold(
      appBar: const AppHeader(title: 'Solicitar factura'),
      body: !sameAccount
          ? const Center(
              child: Text('Vuelve a abrir el pedido desde tu cuenta.'),
            )
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 540),
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Escribe los datos de tu constancia de situación fiscal.',
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          DropdownButtonFormField<String>(
                            initialValue: _type,
                            decoration: const InputDecoration(
                              labelText: 'Tipo de persona',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'FISICA',
                                child: Text('Física'),
                              ),
                              DropdownMenuItem(
                                value: 'MORAL',
                                child: Text('Moral'),
                              ),
                            ],
                            onChanged: _busy
                                ? null
                                : (v) => setState(() => _type = v!),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          _field(
                            'rfc',
                            'RFC',
                            13,
                            hint: personal ? '13 caracteres' : '12 caracteres',
                            pattern: personal
                                ? r'^[A-ZÑ&]{4}[0-9]{6}[A-Z0-9]{3}$'
                                : r'^[A-ZÑ&]{3}[0-9]{6}[A-Z0-9]{3}$',
                          ),
                          _field(
                            'razon_social',
                            personal ? 'Nombre completo' : 'Razón social',
                            255,
                            min: 3,
                          ),
                          _field(
                            'regimen_fiscal',
                            'Régimen fiscal',
                            3,
                            hint: 'Clave de 3 dígitos',
                            keyboard: TextInputType.number,
                            pattern: r'^[0-9]{3}$',
                          ),
                          _field(
                            'direccion_fiscal',
                            'Dirección fiscal',
                            500,
                            min: 5,
                          ),
                          _field(
                            'codigo_postal_fiscal',
                            'Código postal fiscal',
                            5,
                            keyboard: TextInputType.number,
                            pattern: r'^[0-9]{5}$',
                          ),
                          _field(
                            'uso_cfdi',
                            'Uso de CFDI',
                            3,
                            hint: 'Clave de uso',
                            pattern: r'^[A-Z][0-9]{2}$',
                          ),
                          _field(
                            'email_fiscal',
                            'Correo electrónico',
                            254,
                            keyboard: TextInputType.emailAddress,
                          ),
                          const Text(
                            'Revisa tus datos antes de enviar. Te avisaremos por correo cuando tu factura esté disponible.',
                          ),
                          if (_error != null)
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                _error!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          const SizedBox(height: AppSpacing.lg),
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
