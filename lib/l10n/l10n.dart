import 'package:flutter/widgets.dart';

import 'app_localizations.dart';
import 'app_localizations_en.dart';

export 'app_localizations.dart';

/// Text whose words are chosen when it is shown, so that it follows the
/// language even if that changes after the event it is about.
typedef Message = String Function(AppLocalizations l10n);

extension Localized on BuildContext {
  /// The app's texts. English where no localizations are set up, as in tests
  /// that show one widget by itself.
  AppLocalizations get l10n =>
      AppLocalizations.of(this) ?? AppLocalizationsEn();
}
