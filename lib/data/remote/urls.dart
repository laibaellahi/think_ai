import 'package:flutter_dotenv/flutter_dotenv.dart';

class Urls {
  static const String geminiBaseUrl =
      "https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent";

  /// Reads the API key from .env — never hardcode this value in source code
  static String get geminiApiKey => dotenv.env['GEMINI_API_KEY'] ?? '';
}
