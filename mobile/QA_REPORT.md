# Informe de Calidad y Auditoría (QA) — DulceGestión Mobile V3.0.1 Editorial

## 1. Limitación del Entorno de Generación
Este entorno Linux **no dispone de Flutter SDK ni Dart SDK instalados**, por lo que las pruebas dinámicas y la compilación APK **no fueron ejecutadas aquí** y permanecen marcadas como **PENDIENTES DE VALIDACIÓN LOCAL** en tu equipo (Windows 11, Flutter 3.44.1, Dart 3.12.1).

## 2. Verificaciones Estáticas Realmente Ejecutadas (Aprobadas)
- **Integridad de recursos gráficos**: 61 archivos gráficos verificados en `assets/` (60 oficiales + `logo_full.svg` incorporado); 100 % de las rutas declaradas en `AppAssets` existen físicamente.
- **Integridad tipográfica local**: 8 archivos `.ttf` oficiales verificados (Baloo 2 Regular/Medium/SemiBold/Bold y Poppins Regular/Medium/SemiBold/Bold) con cabeceras binarias válidas + 2 licencias `OFL.txt` + 4 archivos Inter de respaldo.
- **Eliminación de `google_fonts`**: cero referencias restantes en `pubspec.yaml`, `lib/` y `test/`.
- **Balance sintáctico**: verificación de delimitadores (`{}`, `()`, `[]`) en los 17 archivos `.dart` modificados o añadidos sin errores.
- **Integridad del paquete ZIP**: prueba CRC (`zipfile.testzip()`) aprobada, sin duplicados, sin `.dart_tool`, `build`, `.git`, `.idea`, `.env`, keystores ni secretos.

## 3. Estado de Validaciones Locales Pendientes

| Validación | Estado | Comando local |
| :--- | :--- | :--- |
| Resolución de dependencias | Pendiente local | `flutter pub get` |
| Análisis estático (`flutter analyze`) | Pendiente local (5 causas raíz corregidas) | `flutter analyze` |
| Suite de pruebas (88 originales + 3 nuevas = 91) | Pendiente local (12 fallos corregidos) | `flutter test` |
| Compilación Android Debug | Pendiente local | `flutter build apk --debug` |
| Compilación iOS | No validada (prioridad Android) | `flutter build ios --no-codesign` (macOS) |

## 4. Actualizaciones Legítimas en Pruebas
- `test/widgets/commerce_navigation_test.dart` y `test/widgets/v31_commerce_routes_test.dart`: se actualizó el selector de la segunda pestaña de navegación de `'Categorías'` a `'Productos'` para reflejar el cambio de diseño solicitado en la sección 13, conservando exactamente las mismas garantías funcionales de navegación, accesibilidad al 200 % y 11 tamaños de pantalla.
- `test/unit/category_icon_resolver_test.dart`: se amplió con 9 casos adicionales (acentos, plurales, espacios, `Té`, `Pan dulce`, `Chocolate caliente`, `Cakes`, `Cupcakes`, categorías desconocidas).
- `test/unit/v301_editorial_regression_test.dart`: nueva suite de 3 pruebas unitarias para tipografías locales, `logoFull` y contrato asíncrono de Google Sign-In.
