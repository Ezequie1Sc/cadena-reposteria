import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../../shared/widgets/inputs/app_inputs.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _firstCtrl;
  late final TextEditingController _lastCtrl;
  late final TextEditingController _phoneCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = ref.read(authProvider).profile;
    _firstCtrl = TextEditingController(text: p?.firstName ?? '');
    _lastCtrl = TextEditingController(text: p?.lastName ?? '');
    _phoneCtrl = TextEditingController(text: p?.phone ?? '');
  }

  @override
  void dispose() {
    _firstCtrl.dispose();
    _lastCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await ref.read(authProvider.notifier).updateProfile(
            firstName: _firstCtrl.text,
            lastName: _lastCtrl.text,
            phone: _phoneCtrl.text,
          );
      if (!mounted) return;
      AppToast.success(
        context,
        'Perfil actualizado',
        'Tus datos se guardaron correctamente.',
      );
      Navigator.of(context).pop();
    } on AppException catch (e) {
      if (mounted) AppToast.error(context, 'No se pudo actualizar', e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppHeader(title: 'Editar perfil'),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            AppTextField(
              controller: _firstCtrl,
              label: 'Nombre',
              validator: (v) => AppValidators.requiredField(v, label: 'Nombre'),
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              controller: _lastCtrl,
              label: 'Apellido',
              validator: (v) =>
                  AppValidators.requiredField(v, label: 'Apellido'),
            ),
            const SizedBox(height: AppSpacing.md),
            AppPhoneField(
              controller: _phoneCtrl,
              label: 'Teléfono',
              validator: AppValidators.optionalRegistrationPhone,
            ),
            const SizedBox(height: AppSpacing.xl),
            AppPrimaryButton(
              label: 'Guardar cambios',
              isLoading: _saving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}
