# Sistema de Diseño — DulceGestión Mobile

## Paletas de color centralizadas (`lib/app/theme/app_colors.dart`)
- **Tema claro — Chocolate & Cream** (predeterminado): Blanco `#FFFFFF` dominante, Chocolate principal `#4A2C23`, Cacao secundario `#795548`, Caramelo `#C49A6C`, Crema `#F8F4EF`, Superficie secundaria `#F5EFE8`, Texto principal `#211915`, Texto secundario `#75655D`, Bordes `#E9E0D8`, Éxito `#15803D`, Error `#DC2626`, Advertencia `#B45309`, Información `#2563EB`.
- **Tema oscuro — Dark Cocoa**: Fondo `#151210`, Superficie principal `#211C19`, Superficie secundaria `#2D2520`, Texto `#F8F4EF` / `#C4B6AA`, Bordes `#3C322B`, Acento y acción principal `#D7B58D` con texto `#211915`.

## Tipografía
Se incluye localmente la familia **Inter** (`Regular`, `Medium`, `SemiBold`, `Bold` con licencia `OFL-LICENSE.txt`) en `assets/fonts/` para garantizar renderizado sin conexión. Puede sustituirse por Manrope o Geist actualizando `assets/fonts/` y `AppTypography.fontFamily`.

## Tokens
- **Espaciado (`AppSpacing`)**: `4, 8, 12, 16, 20, 24, 32, 40, 48`.
- **Radios (`AppRadius`)**: `8, 12, 16, 20, 24, pill(999)`.
- **Extensión (`DulceThemeExtension`)**: Expone colores semánticos y de encabezados para ambos temas mediante `context.dulce`.
