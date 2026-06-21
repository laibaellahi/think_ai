import 'package:flutter/material.dart';
import 'package:sentiment_dart/sentiment_dart.dart';

// ─────────────────────────────────────────────────────────────────────────────
// SentimentService
// Lightweight on-device sentiment analysis using sentiment_dart.
// No model download needed — runs synchronously.
// ─────────────────────────────────────────────────────────────────────────────

enum MessageSentiment { positive, negative, neutral }

class SentimentService {
  /// Analyzes text and returns a sentiment enum.
  static MessageSentiment analyze(String text) {
    final result = Sentiment.analysis(text);
    final score = result.score.toDouble();

    if (score > 0.15) return MessageSentiment.positive;
    if (score < -0.15) return MessageSentiment.negative;
    return MessageSentiment.neutral;
  }

  /// Returns the raw score.
  static double score(String text) {
    final result = Sentiment.analysis(text);
    return result.score.toDouble();
  }

  /// Color associated with the sentiment.
  static Color colorFor(MessageSentiment s) {
    switch (s) {
      case MessageSentiment.positive:
        return Colors.green.shade400;
      case MessageSentiment.negative:
        return Colors.red.shade400;
      case MessageSentiment.neutral:
        return Colors.grey.shade500;
    }
  }

  /// Emoji indicator for the sentiment.
  static String emojiFor(MessageSentiment s) {
    switch (s) {
      case MessageSentiment.positive:
        return '😊';
      case MessageSentiment.negative:
        return '😟';
      case MessageSentiment.neutral:
        return '😐';
    }
  }

  /// Numeric value for mood analytics.
  static int numericValue(MessageSentiment s) {
    switch (s) {
      case MessageSentiment.positive:
        return 1;
      case MessageSentiment.negative:
        return -1;
      case MessageSentiment.neutral:
        return 0;
    }
  }
}