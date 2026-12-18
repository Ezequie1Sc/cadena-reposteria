import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/config/app_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app/app.dart';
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
  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const DulceGestionApp(),
    ),
  );
}
