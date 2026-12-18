import 'package:flutter/widgets.dart';

import 'app_localizations_gen.dart';

extension CommerceLocalizations on BuildContext {
  AppLocalizations get commerceText =>
      AppLocalizations.of(this) ?? lookupAppLocalizations(const Locale('es'));
}
