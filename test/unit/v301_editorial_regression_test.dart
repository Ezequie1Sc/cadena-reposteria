import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/app/theme/app_typography.dart';
import 'package:dulcegestion_mobile/core/constants/app_assets.dart';
import 'package:dulcegestion_mobile/core/errors/app_exception.dart';
import 'package:dulcegestion_mobile/features/auth/domain/services/external_auth_contract.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('V3.0.1 Editorial — Regresiones fundamentales', () {
    test('AppTypography usa Baloo 2 y Poppins locales en temas claro y oscuro',
        () {
      final lightText = AppTheme.light.textTheme;
      final darkText = AppTheme.dark.textTheme;

      expect(
        lightText.displaySmall?.fontFamily,
        AppTypography.displayFontFamily,
      );
      expect(lightText.headlineMedium?.fontFamily, 'Baloo 2');
      expect(lightText.titleLarge?.fontFamily, 'Baloo 2');
      expect(lightText.bodyMedium?.fontFamily, AppTypography.bodyFontFamily);
      expect(lightText.bodyMedium?.fontFamily, 'Poppins');
      expect(lightText.labelLarge?.fontWeight, FontWeight.w600);

      expect(darkText.headlineMedium?.fontFamily, 'Baloo 2');
      expect(darkText.bodyMedium?.fontFamily, 'Poppins');
    });

    test('AppAssets expone el logotipo principal oficial logo_full', () {
      expect(AppAssets.logoFull, 'assets/branding/logo_full.svg');
      expect(AppAssets.logoWordmark, 'assets/branding/logo_wordmark.svg');
      expect(AppAssets.logoInverse, 'assets/branding/logo_inverse.svg');
    });

    test(
        'UnsupportedGoogleSignInAdapter entrega AppException de forma asíncrona',
        () async {
      const adapter = UnsupportedGoogleSignInAdapter();
      final future = adapter.authenticate(nonce: 'test-nonce');
      await expectLater(
        future,
        throwsA(
          isA<AppException>().having(
            (e) => e.type,
            'type',
            AppErrorType.forbidden,
          ),
        ),
      );
    });
  });
}
