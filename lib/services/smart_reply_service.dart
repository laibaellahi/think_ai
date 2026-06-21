import 'package:flutter/material.dart';
import 'package:google_mlkit_smart_reply/google_mlkit_smart_reply.dart';
import '../model/message_model.dart';

// ─────────────────────────────────────────────────────────────
// SmartReplyService
// Generates contextual quick reply suggestions
// using Google ML Kit Smart Reply (offline).
// ─────────────────────────────────────────────────────────────

class SmartReplyService {
  /// Returns up to 3 smart reply suggestions
  Future<List<String>> getSuggestions(
      List<MessageModel> messages,
      ) async {
    if (messages.isEmpty) return [];

    final smartReply = SmartReply();

    try {
      // Take last 10 messages in chronological order
      final recent = messages
          .take(10)
          .toList()
          .reversed
          .toList();

      for (final msg in recent) {
        // Skip null or empty messages
        if (msg.msg == null || msg.msg!.trim().isEmpty) {
          continue;
        }

        // Convert timestamp safely
        final timestamp =
            int.tryParse(msg.sendAt ?? '') ??
                DateTime.now().millisecondsSinceEpoch;

        // Add message to Smart Reply conversation
        if (msg.sendId == 0) {
          // User message
          smartReply.addMessageToConversationFromLocalUser(
            msg.msg!,
            timestamp,
          );
        } else {
          // Bot message
          smartReply.addMessageToConversationFromRemoteUser(
            msg.msg!,
            timestamp,
            'ThinkAI',
          );
        }
      }

      // Get suggestions
      final response = await smartReply.suggestReplies();

      debugPrint(
        '[SmartReply] Status: ${response.status}, '
            'Suggestions: ${response.suggestions}',
      );

      // Return only successful suggestions
      if (response.status ==
          SmartReplySuggestionResultStatus.success) {
        return response.suggestions.take(3).toList();
      }

      return [];
    } catch (e) {
      debugPrint('[SmartReply] Error: $e');
      return [];
    } finally {
      await smartReply.close();
    }
  }
}