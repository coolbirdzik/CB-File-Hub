import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:material_ui/material_ui.dart';
import 'app_localizations.dart';
import 'chinese_localizations.dart';
import 'english_localizations.dart';
import 'turkish_localizations.dart';
import 'vietnamese_localizations.dart';

class AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return ['en', 'vi', 'tr', 'zh'].contains(locale.languageCode);
  }

  @override
  Future<AppLocalizations> load(Locale locale) {
    // All strings ship in Dart. Flutter can build the localized shell in
    // the same frame without waiting for an asynchronous delegate.
    return SynchronousFuture<AppLocalizations>(switch (locale.languageCode) {
      'en' => EnglishLocalizations(),
      'tr' => TurkishLocalizations(),
      'zh' => ChineseLocalizations(),
      _ => VietnameseLocalizations(),
    });
  }

  @override
  bool shouldReload(AppLocalizationsDelegate old) => false;
}
