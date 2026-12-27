import '../../../app/localization/commerce_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/feedback/app_toast.dart';
import '../../catalog/domain/entities/catalog_models.dart';
import 'providers/cart_provider.dart';

Future<bool> addWithCartFeedback(
  BuildContext context,
  WidgetRef ref,
  BranchProduct product, {
  int quantity = 1,
}) async {
  try {
    final added = await ref
        .read(cartProvider.notifier)
        .addProduct(product, quantity: quantity);
    if (!context.mounted) return added;
    if (!added) {
      AppToast.warning(context, 'Stock insuficiente', 'Ajusta la cantidad.');
      return false;
    }
    AppToast.success(context, context.commerceText.cartAdded);
    await HapticFeedback.selectionClick();
    return true;
  } catch (_) {
    if (context.mounted) {
      AppToast.error(context, 'No se guardó el cambio', 'Intenta de nuevo.');
    }
    return false;
  }
}
