import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_shadows.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/date_formatters.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../../shared/widgets/inputs/app_inputs.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../../../auth/domain/entities/auth_session.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});

  @override
  ConsumerState<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends ConsumerState<SecurityScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _saving = false;
  bool _loggingOutAll = false;
  String? _revokingSessionId;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitPassword() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await ref.read(authProvider.notifier).changePassword(
            currentPassword: _currentCtrl.text,
            newPassword: _newCtrl.text,
          );
      if (!mounted) return;
      AppToast.success(
        context,
        'Contraseña actualizada',
        'Por seguridad, inicia sesión nuevamente con tu nueva contraseña.',
      );
      context.go(AppRoutes.login);
    } on AppException catch (e) {
      if (mounted) AppToast.error(context, 'No se pudo cambiar', e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _revokeSession(AuthSessionInfo session, bool isCurrent) async {
    if (_revokingSessionId != null) return;
    final ok = await AppConfirmationDialog.show(
      context: context,
      title: isCurrent ? 'Cerrar esta sesión' : 'Revocar sesión',
      message: isCurrent
          ? 'Cerrarás tu sesión activa en este dispositivo y volverás a la pantalla de acceso.'
          : 'Se revocará la sesión ${session.shortReference} de forma inmediata.',
      confirmLabel: isCurrent ? 'Cerrar sesión' : 'Revocar',
      destructive: true,
    );
    if (!ok || !mounted) return;

    setState(() => _revokingSessionId = session.id);
    try {
      final closedCurrent =
          await ref.read(authProvider.notifier).revokeSession(session.id);
      if (!mounted) return;
      if (closedCurrent) {
        AppToast.info(context, 'Sesión cerrada', 'Tu sesión fue revocada.');
        context.go(AppRoutes.login);
      } else {
        AppToast.success(
          context,
          'Sesión revocada',
          'La sesión seleccionada ya no tiene acceso.',
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        AppToast.error(context, 'No se pudo revocar', e.message);
      }
    } finally {
      if (mounted) setState(() => _revokingSessionId = null);
    }
  }

  Future<void> _logoutAllSessions() async {
    if (_loggingOutAll) return;
    final ok = await AppConfirmationDialog.show(
      context: context,
      title: 'Cerrar sesión en todos los dispositivos',
      message:
          'Se revocarán todas las sesiones persistentes y el acceso actual en este dispositivo.',
      confirmLabel: 'Cerrar todas',
      destructive: true,
    );
    if (!ok || !mounted) return;

    setState(() => _loggingOutAll = true);
    try {
      await ref.read(authProvider.notifier).logout();
      if (!mounted) return;
      AppToast.info(
        context,
        'Sesiones cerradas',
        'Todas las sesiones activas fueron revocadas.',
      );
      context.go(AppRoutes.login);
    } finally {
      if (mounted) setState(() => _loggingOutAll = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(authSessionsProvider);
    final currentSessionId = ref.watch(authProvider).sessionId;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppHeader(
        title: 'Seguridad y sesiones',
        actions: [
          IconButton(
            tooltip: 'Actualizar sesiones',
            onPressed: () => ref.invalidate(authSessionsProvider),
            icon: const Icon(LucideIcons.refreshCw, size: 18),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(authSessionsProvider),
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Sesiones activas',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: cs.primary,
                      ),
                    ),
                  ),
                  Icon(LucideIcons.shieldCheck, size: 20, color: cs.primary),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Consulta tus sesiones persistentes registradas en DulceGestión y revoca cualquiera que ya no utilices.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.dulce.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              sessionsAsync.when(
                loading: () => Container(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: AppRadius.borderXl,
                    border: Border.all(color: context.dulce.border),
                  ),
                  child: const Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    ),
                  ),
                ),
                error: (err, _) => Container(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: AppRadius.borderXl,
                    border: Border.all(color: context.dulce.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        err is AppException
                            ? err.message
                            : 'No pudimos cargar tus sesiones activas.',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppOutlinedButton(
                        label: 'Reintentar',
                        onPressed: () => ref.invalidate(authSessionsProvider),
                      ),
                    ],
                  ),
                ),
                data: (sessions) {
                  if (sessions.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: cs.surface,
                        borderRadius: AppRadius.borderXl,
                        border: Border.all(color: context.dulce.border),
                      ),
                      child: Text(
                        'No hay sesiones persistentes registradas en el servidor.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: context.dulce.textSecondary,
                        ),
                      ),
                    );
                  }
                  return Column(
                    children: sessions.map((session) {
                      final isCurrent = currentSessionId != null &&
                          session.id == currentSessionId;
                      final busy = _revokingSessionId == session.id;
                      return Container(
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: AppRadius.borderXl,
                          border: Border.all(
                            color: isCurrent
                                ? cs.primary.withValues(alpha: 0.45)
                                : context.dulce.border,
                          ),
                          boxShadow: isDark
                              ? AppShadows.cardDark
                              : AppShadows.cardLight,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: context.dulce.searchFill,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    LucideIcons.smartphone,
                                    size: 18,
                                    color: cs.primary,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Sesión ${session.shortReference}',
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (isCurrent)
                                        Container(
                                          margin: const EdgeInsets.only(top: 3),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: context.dulce.success
                                                .withValues(alpha: 0.14),
                                            borderRadius: AppRadius.borderPill,
                                          ),
                                          child: Text(
                                            'Sesión actual',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: context.dulce.success,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => _revokeSession(
                                            session,
                                            isCurrent,
                                          ),
                                  style: TextButton.styleFrom(
                                    foregroundColor: cs.error,
                                  ),
                                  child: busy
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Text(isCurrent ? 'Cerrar' : 'Revocar'),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'Iniciada: ${AppDateFormatters.shortDateTime(session.createdAt)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: context.dulce.textSecondary,
                              ),
                            ),
                            Text(
                              'Última actividad: ${AppDateFormatters.shortDateTime(session.lastActivityAt)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: context.dulce.textSecondary,
                              ),
                            ),
                            Text(
                              'Vence: ${AppDateFormatters.shortDateTime(session.expiresAt)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: context.dulce.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton.icon(
                onPressed: _loggingOutAll ? null : _logoutAllSessions,
                style: OutlinedButton.styleFrom(
                  foregroundColor: cs.error,
                  side: BorderSide(color: cs.error.withValues(alpha: 0.6)),
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(LucideIcons.logOut, size: 18),
                label: Text(
                  _loggingOutAll
                      ? 'Cerrando sesiones...'
                      : 'Cerrar sesión en todos los dispositivos',
                ),
              ),
              const SizedBox(height: AppSpacing.xxl),
              Text(
                'Cambiar contraseña',
                style: theme.textTheme.titleLarge?.copyWith(color: cs.primary),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'La nueva contraseña debe tener entre ${AppValidators.newPasswordMinLength} y 128 caracteres. Al cambiarla se cerrarán tus sesiones activas.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.dulce.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppPasswordField(
                controller: _currentCtrl,
                label: 'Contraseña actual',
                validator: AppValidators.loginPassword,
              ),
              const SizedBox(height: AppSpacing.md),
              AppPasswordField(
                controller: _newCtrl,
                label: 'Nueva contraseña (15–128 caracteres)',
                validator: AppValidators.newPassword,
              ),
              const SizedBox(height: AppSpacing.md),
              AppPasswordField(
                controller: _confirmCtrl,
                label: 'Confirmar nueva contraseña',
                validator: (v) =>
                    AppValidators.confirmPassword(v, _newCtrl.text),
              ),
              const SizedBox(height: AppSpacing.xl),
              AppPrimaryButton(
                label: 'Actualizar contraseña',
                isLoading: _saving,
                onPressed: _submitPassword,
              ),
              const SizedBox(height: AppSpacing.xxl),
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: context.dulce.creamSurface,
                  borderRadius: AppRadius.borderLg,
                  border: Border.all(color: context.dulce.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Eliminación de cuenta',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'El backend FastAPI V3.5.0 aún no expone un endpoint de autoeliminación de cuenta para clientes. Antes de publicar en Google Play o App Store deberá habilitarse dicho flujo.',
                      style: theme.textTheme.bodySmall,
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
