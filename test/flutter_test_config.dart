import 'dart:async';
import 'package:flutter_test/flutter_test.dart';

/// Configuración global de pruebas Flutter.
/// Las tipografías oficiales Baloo 2 y Poppins se cargan 100 % localmente desde
/// assets/fonts/ sin descargas en tiempo de ejecución.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await testMain();
}
