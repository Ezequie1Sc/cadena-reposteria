# Inventario de cambios

Comparación SHA-256 con el respaldo de 418 archivos fuente y documentación. El respaldo comprimido tiene 12 875 715 bytes y contiene 17 329 463 bytes sin comprimir. Se verificó cada archivo. El inventario base está en .work/inventory.json del workspace. No se copiaron configuraciones de firma privadas, variables de entorno, cachés, copias históricas comprimidas ni binarios compilados. El ejemplo de firma se conservó en el respaldo y se excluyó de la entrega.

Respaldo local — .work/DulceGestion-Mobile-V3.2.2-Backup-20261212-202942.zip

SHA-256 — A39BE3D9EE99EBAB5C200CCB02CBA18DFB987DBF2343C09C55B13A98D46E829A

## Modificados (36)

- android/app/src/main/kotlin/com/dulcegestion/mobile/MainActivity.kt
- android/app/src/main/kotlin/com/dulcegestion/mobile/MercadoPagoCardCaptureActivity.kt
- android/app/src/main/kotlin/com/dulcegestion/mobile/MercadoPagoSdkBridge.kt
- android/app/src/main/kotlin/com/dulcegestion/mobile/NativePaymentChannelHandler.kt
- android/settings.gradle.kts
- lib/app/app.dart
- lib/bootstrap.dart
- lib/core/config/app_config.dart
- lib/core/network/auth_interceptor.dart
- lib/core/network/dio_client.dart
- lib/core/storage/secure_storage_service.dart
- lib/features/auth/domain/services/external_auth_contract.dart
- lib/features/auth/presentation/screens/login_screen.dart
- lib/features/auth/presentation/screens/register_screen.dart
- lib/features/checkout/presentation/screens/checkout_screen.dart
- lib/features/payments/data/commercial_payment.dart
- lib/features/payments/data/financial_recovery_journal.dart
- lib/features/payments/data/repositories/native_payment_repository.dart
- lib/features/payments/domain/entities/saved_card.dart
- lib/features/payments/domain/services/payment_gateway_adapter.dart
- lib/features/payments/presentation/providers/saved_cards_provider.dart
- lib/features/payments/presentation/screens/add_card_screen.dart
- lib/features/payments/presentation/screens/payment_methods_screen.dart
- lib/features/payments/presentation/screens/purchase_screen.dart
- lib/features/payments/presentation/screens/saved_cards_screen.dart
- lib/features/payments/presentation/widgets/checkout_payment_selector_sheet.dart
- lib/features/settings/presentation/screens/settings_screen.dart
- pubspec.yaml
- README.md
- test/unit/external_auth_contract_test.dart
- test/unit/v322_environment_and_recovery_test.dart
- test/widgets/commercial_payment_test.dart
- test/widgets/payment_v310_experience_test.dart
- test/widgets/v31_commerce_routes_test.dart
- test/widgets/v320_wallet_and_card_experience_test.dart
- test/widgets/v321_checkout_wallet_selector_test.dart

## Creados (66)

- docs/BUILD_AND_INSTALLATION_V3.2.3.md
- docs/CHANGESET_V3.2.3.md
- docs/ENVIRONMENT_ISOLATION_V3.2.3.md
- docs/FINANCIAL_RECOVERY_JOURNAL_V3.2.3.md
- docs/FINANCIAL_SECURITY_ARCHITECTURE_V3.2.3.md
- docs/MERCADO_PAGO_SANDBOX_TEST_PLAN_V3.2.3.md
- docs/MOBILE_V3.2.3_RELEASE_NOTES.md
- docs/NATIVE_PAYMENT_INTEGRATION_V3.2.3.md
- docs/PLAN_V3.2.3.md
- docs/RELEASE_CERTIFICATION_V3.2.3.md
- docs/SECURITY_REMEDIATION_V3.2.3.md
- docs/TEST_REPORT_V3.2.3.md
- lib/core/network/origin_guard.dart
- lib/features/payments/data/financial_coordinator.dart
- test/unit/v323_bootstrap_test.dart
- test/unit/v323_financial_test.dart
- docs/evidence/v3.2.3-fixtures/ contiene 50 capturas sintéticas de widgets, 25 por tema.

## Eliminados

Ningún archivo de origen. Los cambios de artefactos generados y configuración local del SDK quedan fuera de la comparación.
