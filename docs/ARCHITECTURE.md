# Arquitectura — DulceGestión Mobile V1.0

## Principios arquitectónicos
El proyecto adopta una **arquitectura modular por funcionalidades** inspirada en Clean Architecture, adaptada al tamaño real del dominio móvil para evitar capas vacías innecesarias:

- `lib/app/`: Punto de ensamblaje (`app.dart`), enrutamiento declarativo (`router/`), sistema de diseño centralizado (`theme/`) y localización (`localization/`).
- `lib/core/`: Infraestructura transversal sin dependencias de UI — configuración `--dart-define`, cliente Dio, interceptores de autenticación y errores, almacenamiento cifrado (`FlutterSecureStorage`), preferencias no sensibles (`SharedPreferences`), aritmética monetaria en centavos (`Money`), validadores alineados a Pydantic y gestor de idempotencia (`IdempotencyManager`).
- `lib/shared/`: Biblioteca completa de widgets reutilizables (`buttons`, `inputs`, `cards`, `dialogs`, `feedback`, `loading`, `navigation`, `images`, `commerce`) y providers base.
- `lib/features/<modulo>/`: Cada funcionalidad encapsula `domain/entities/`, `data/repositories/` y `presentation/{providers,screens}/`.

## Reglas de dependencia
1. Las pantallas y widgets nunca invocan `Dio` directamente; consumen providers Riverpod.
2. Ningún módulo se conecta directamente a Supabase; toda operación comercial pasa por FastAPI V3.2.
3. Los modelos de dominio son inmutables (`Equatable`) y tipados estrictamente (`strict-casts`, `strict-inference`, `strict-raw-types`).
