import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';

class LanguageService {
  final LanguageIdentifier _identifier = LanguageIdentifier(confidenceThreshold: 0.5);

  /// Returns BCP-47 language tag, e.g. "ur", "en", "ar".
  /// Falls back to "en" if detection fails.
  Future<String> detect(String text) async {
    if (text.trim().length < 5) return 'en';
    try {
      final tag = await _identifier.identifyLanguage(text);
      return tag == 'und' ? 'en' : tag;
    } catch (_) {
      return 'en';
    } finally {
      await _identifier.close();
    }
  }

  static String buildLocalizedPrompt(String languageTag, String message) {
    if (languageTag == 'en') return message;
    return 'Reply in the same language as the user (language code: $languageTag).\n\n$message';
  }
}