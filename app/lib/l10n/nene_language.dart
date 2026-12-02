import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'vietnamese.dart';

final _placeholder = RegExp(r'\{([a-zA-Z]+)\}');

enum NeneLanguage {
  english('en', 'English'),
  vietnamese('vi', 'Tiếng Việt');

  const NeneLanguage(this.code, this.label);

  final String code;
  final String label;

  Locale get locale => Locale(code);

  static NeneLanguage of(BuildContext context) =>
      fromCode(Localizations.maybeLocaleOf(context)?.languageCode) ?? english;

  static NeneLanguage? fromCode(String? code) {
    for (final language in values) {
      if (language.code == code) return language;
    }
    return null;
  }
}

extension NeneStrings on BuildContext {
  /// Translate interface copy, then fill in values without translating data.
  String tr(String message, [Map<String, Object> values = const {}]) {
    final translation = NeneLanguage.of(this) == NeneLanguage.vietnamese
        ? vietnamese[message] ?? message
        : message;
    if (values.isEmpty) return translation;
    return translation.replaceAllMapped(
      _placeholder,
      (match) => values[match[1]]?.toString() ?? match[0]!,
    );
  }
}

/// Stores the display preference locally, independently of sign-in.
class NeneLanguagePreference {
  static const _key = 'nene.display_language';
  late final _preferences = SharedPreferencesAsync();

  Future<NeneLanguage?> load() async {
    try {
      return NeneLanguage.fromCode(await _preferences.getString(_key));
    } catch (_) {
      return null;
    }
  }

  Future<void> save(NeneLanguage language) async {
    try {
      await _preferences.setString(_key, language.code);
    } catch (_) {
      // The new language still applies when local storage is unavailable.
    }
  }
}
