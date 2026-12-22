import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/config/app_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app/app.dart';
import 'core/storage/environment_origin_guard.dart';
import 'core/storage/secure_storage_service.dart';
import 'shared/providers/core_providers.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final info = await const MethodChannel('dulcegestion/native_payment')
        .invokeMapMethod<String, dynamic>('getEnvironmentInfo');
    if (!AppConfig.matchesAndroid(info)) throw StateError('Ambiente inválido');
  } catch (_) {
    runApp(
      const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Text(
                'Configuración inválida. Instala la versión autorizada para este ambiente.',
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }
  await initializeDateFormatting('es_MX');
  final SharedPreferences prefs;
  try {
    // Aislamiento de datos locales por ambiente, antes de crear cualquier
    // cliente HTTP, interceptor, sesión o recuperación financiera.
    prefs = await SharedPreferences.getInstance();
    await EnvironmentOriginGuard(
      secure: SecureStorageService(),
      prefs: prefs,
    ).ensure();
  } catch (_) {
    runApp(
      const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No fue posible preparar el almacenamiento seguro. '
                  'Cierra y vuelve a abrir la aplicación.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const DulceGestionApp(),
    ),
  );
}
