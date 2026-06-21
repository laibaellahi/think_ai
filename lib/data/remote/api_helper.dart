import 'dart:convert';
import 'dart:io';
import 'package:chat_bot_app/data/remote/urls.dart';
import 'package:http/http.dart' as http;
class ApiHelper {
  Future<dynamic> sendMsgApi({required String msg}) async {
    try {
      var response = await http.post(
        Uri.parse("${Urls.geminiBaseUrl}?key=${Urls.geminiApiKey}"),
        headers: {
          "Content-Type": "application/json",
        },
        body: jsonEncode({
          "contents": [
            {
              "role": "user",
              "parts": [
                {"text": msg}
              ]
            }
          ]
        }),
      );
      if (response.statusCode == 200) {
        var data = jsonDecode(response.body);
        if (data['error'] != null) {
          throw HttpException(data['error']['message']);
        }
        // ✅ Ensure we always return a Map, never null
        if (data is! Map<String, dynamic>) {
          throw HttpException("Unexpected response format");
        }
        return data;
      } else {
        // ✅ Handle non-200 responses explicitly
        throw HttpException("Server error: ${response.statusCode} - ${response.body}");
      }
    } catch (e) {
      throw HttpException(e.toString());
    }
  }
}