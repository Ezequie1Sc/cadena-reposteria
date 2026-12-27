import 'package:dulcegestion_mobile/core/constants/app_assets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppAssets.categoryIconForName', () {
    test('resuelve categorías comerciales comunes sin hardcodear catálogo', () {
      expect(AppAssets.categoryIconForName('Todos'), AppAssets.categoryAll);
      expect(AppAssets.categoryIconForName('Pasteles de boda'), AppAssets.categoryCakes);
      expect(AppAssets.categoryIconForName('Panadería Artesanal'), AppAssets.categoryBakery);
      expect(AppAssets.categoryIconForName('Chocolates finos'), AppAssets.categoryChocolates);
      expect(AppAssets.categoryIconForName('Galletas'), AppAssets.categoryCookies);
      expect(AppAssets.categoryIconForName('Croissants'), AppAssets.categoryCroissants);
      expect(AppAssets.categoryIconForName('Cupcakes'), AppAssets.categoryCupcakes);
      expect(AppAssets.categoryIconForName('Donas glaseadas'), AppAssets.categoryDonuts);
      expect(AppAssets.categoryIconForName('Bebidas frías'), AppAssets.categoryDrinks);
      expect(AppAssets.categoryIconForName('Flan napolitano'), AppAssets.categoryFlan);
      expect(AppAssets.categoryIconForName('Postres individuales'), AppAssets.categoryDesserts);
    });

    test('usa icono genérico oficial para categorías nuevas del backend', () {
      expect(
        AppAssets.categoryIconForName('Temporada Navideña Especial'),
        AppAssets.categoryDefault,
      );
      expect(
        AppAssets.categoryIconForName('Sin Gluten'),
        AppAssets.categoryDefault,
      );
      expect(
        AppAssets.categoryIconForName('Edición Limitada'),
        AppAssets.categoryDefault,
      );
    });

    test('maneja acentos, plurales, espacios y casos ambiguos con prioridad correcta', () {
      expect(AppAssets.categoryIconForName('  CUPCAKES  '), AppAssets.categoryCupcakes);
      expect(AppAssets.categoryIconForName('Cakes'), AppAssets.categoryCakes);
      expect(AppAssets.categoryIconForName('Pan dulce'), AppAssets.categoryBakery);
      expect(AppAssets.categoryIconForName('Té'), AppAssets.categoryDrinks);
      expect(AppAssets.categoryIconForName('Té chai helado'), AppAssets.categoryDrinks);
      expect(AppAssets.categoryIconForName('Chocolate caliente'), AppAssets.categoryDrinks);
      expect(AppAssets.categoryIconForName('Chocolates artesanales'), AppAssets.categoryChocolates);
      expect(AppAssets.categoryIconForName('Flan'), AppAssets.categoryFlan);
      expect(AppAssets.categoryIconForName('Donas'), AppAssets.categoryDonuts);
    });

    test('incluye exactamente los cuatro banners demostrativos V5.0', () {
      expect(AppAssets.homeBanners.length, 4);
      expect(
        AppAssets.homeBanners.map((b) => b.assetPath).toSet().length,
        4,
      );
    });

    test('las fotografías de categoría siguen la misma clasificación', () {
      expect(
        AppAssets.categoryPhotoForName('Pasteles'),
        'assets/category/category_cakes.webp',
      );
      expect(
        AppAssets.categoryPhotoForName('Cupcakes de vainilla'),
        'assets/category/category_cupcakes.webp',
      );
      expect(
        AppAssets.categoryPhotoForName('Categoría nueva'),
        AppAssets.categoryPhotoDefault,
      );
    });
  });
}
