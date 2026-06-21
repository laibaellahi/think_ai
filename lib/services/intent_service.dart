import '../data/remote/api_helper.dart';

enum ChatIntent {
  codingHelp,
  mathProblem,
  creativeWriting,
  quiz,
  generalChat,
}

class IntentService {
  static const _intentMap = {
    'coding':   ChatIntent.codingHelp,
    'math':     ChatIntent.mathProblem,
    'creative': ChatIntent.creativeWriting,
    'quiz':     ChatIntent.quiz,
    'general':  ChatIntent.generalChat,
  };

  static const _systemPrompts = {
    ChatIntent.codingHelp:
    'You are an expert software engineer. Provide clean, well-commented code with explanations.',
    ChatIntent.mathProblem:
    'You are a math tutor. Show step-by-step solutions and explain each step clearly.',
    ChatIntent.creativeWriting:
    'You are a creative writing assistant. Be imaginative, vivid, and engaging.',
    ChatIntent.quiz:
    'You are a quiz master. Ask one question at a time, give hints if requested, then reveal the answer.',
    ChatIntent.generalChat:
    'You are a helpful, friendly assistant named ThinkAI.',
  };

  /// Detects intent from the user message using a lightweight Gemini call.
  Future<ChatIntent> detect(String message) async {
    try {
      final result = await ApiHelper().sendMsgApi(
        msg: '''Classify this message into exactly one category and reply with ONLY that word:
coding | math | creative | quiz | general

Message: "$message"''',
      );
      final text = (result['candidates'][0]['content']['parts'][0]['text'] as String)
          .trim().toLowerCase();
      return _intentMap[text] ?? ChatIntent.generalChat;
    } catch (_) {
      return ChatIntent.generalChat;
    }
  }

  /// Builds the final prompt with a system preamble.
  static String buildPrompt(ChatIntent intent, String userMessage) {
    final system = _systemPrompts[intent] ?? '';
    return '$system\n\nUser: $userMessage';
  }
}