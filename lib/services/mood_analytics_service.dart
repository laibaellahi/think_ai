import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'sentiment_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DayMood — one row of mood data
// ─────────────────────────────────────────────────────────────────────────────
class DayMood {
  final String date;   // YYYY-MM-DD
  final int total;     // total bot messages recorded that day
  final int score;     // sum of numeric sentiment values

  const DayMood({
    required this.date,
    required this.total,
    required this.score,
  });

  /// -1.0 (very negative) → 0.0 (neutral) → +1.0 (very positive)
  double get average => total > 0 ? score / total : 0.0;

  /// 0.0 → 1.0, used by LinearProgressIndicator
  double get progressValue => ((average + 1.0) / 2.0).clamp(0.0, 1.0);

  Color get color {
    if (average > 0.1) return Colors.green.shade400;
    if (average < -0.1) return Colors.red.shade400;
    return Colors.grey.shade500;
  }

  String get emoji {
    if (average > 0.1) return '😊';
    if (average < -0.1) return '😟';
    return '😐';
  }

  Map<String, dynamic> toJson() => {
    'date': date,
    'total': total,
    'score': score,
  };

  factory DayMood.fromJson(Map<String, dynamic> j) => DayMood(
    date: j['date'] as String? ?? '',
    total: (j['total'] as num? ?? 0).toInt(),
    score: (j['score'] as num? ?? 0).toInt(),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// MoodAnalyticsService
// PRIMARY storage  → Firestore  (when user is logged in)
// FALLBACK storage → SharedPreferences  (always works, even offline / anon)
// ─────────────────────────────────────────────────────────────────────────────
class MoodAnalyticsService {
  static const _prefKey = 'mood_log_local';

  // ── helpers ────────────────────────────────────────────────────────────────
  String _todayKey() => DateTime.now().toIso8601String().substring(0, 10);

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  CollectionReference? get _moodLog {
    final uid = _uid;
    if (uid == null || uid.isEmpty) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('mood_log');
  }

  // ── WRITE ──────────────────────────────────────────────────────────────────

  /// Call after every bot reply. Always writes to local prefs; also writes
  /// to Firestore when the user is signed in.
  Future<void> recordBotMessage(String text) async {
    final sentiment = SentimentService.analyze(text);
    final numVal = SentimentService.numericValue(sentiment);
    final dayKey = _todayKey();

    debugPrint('[Mood] recording  day=$dayKey  sentiment=${sentiment.name}  numVal=$numVal');

    // 1️⃣ Always write to SharedPreferences (works offline + anon)
    await _writeLocal(dayKey, numVal);

    // 2️⃣ Also write to Firestore when signed in
    final col = _moodLog;
    if (col != null) {
      try {
        await col.doc(dayKey).set({
          'date': dayKey,
          'total': FieldValue.increment(1),
          'score': FieldValue.increment(numVal),
        }, SetOptions(merge: true));
        debugPrint('[Mood] Firestore write OK');
      } catch (e) {
        debugPrint('[Mood] Firestore write failed: $e  → local data still saved');
      }
    } else {
      debugPrint('[Mood] user not signed in → local-only write');
    }
  }

  Future<void> _writeLocal(String dayKey, int numVal) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      final Map<String, dynamic> log =
      raw != null ? Map<String, dynamic>.from(jsonDecode(raw)) : {};

      final existing = log[dayKey] != null
          ? DayMood.fromJson(Map<String, dynamic>.from(log[dayKey]))
          : DayMood(date: dayKey, total: 0, score: 0);

      log[dayKey] = DayMood(
        date: dayKey,
        total: existing.total + 1,
        score: existing.score + numVal,
      ).toJson();

      await prefs.setString(_prefKey, jsonEncode(log));
      debugPrint('[Mood] local write OK  total=${log[dayKey]['total']}  score=${log[dayKey]['score']}');
    } catch (e) {
      debugPrint('[Mood] local write error: $e');
    }
  }

  // ── READ ───────────────────────────────────────────────────────────────────

  /// Returns the last [days] days of mood data, oldest first.
  /// Merges Firestore + local so you always see something even if one fails.
  Future<List<DayMood>> getHistory({int days = 7}) async {
    final localData  = await _readLocal(days);
    final cloudData  = await _readFirestore(days);

    // Merge: cloud wins when both have an entry for the same day
    final Map<String, DayMood> merged = {
      for (var d in localData) d.date: d,
      for (var d in cloudData) d.date: d,
    };

    final sorted = merged.values.toList()
      ..sort((a, b) => a.date.compareTo(b.date)); // oldest first

    debugPrint('[Mood] getHistory → ${sorted.length} days (local=${localData.length}, cloud=${cloudData.length})');
    return sorted.take(days).toList();
  }

  Future<List<DayMood>> _readLocal(int days) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw == null) return [];

      final Map<String, dynamic> log =
      Map<String, dynamic>.from(jsonDecode(raw));

      final list = log.values
          .map((v) => DayMood.fromJson(Map<String, dynamic>.from(v)))
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));

      return list.take(days).toList();
    } catch (e) {
      debugPrint('[Mood] local read error: $e');
      return [];
    }
  }

  Future<List<DayMood>> _readFirestore(int days) async {
    final col = _moodLog;
    if (col == null) return [];
    try {
      final snap = await col
          .orderBy('date', descending: true)
          .limit(days)
          .get();
      return snap.docs.map((d) {
        return DayMood.fromJson(Map<String, dynamic>.from(
            d.data() as Map<String, dynamic>));
      }).toList();
    } catch (e) {
      debugPrint('[Mood] Firestore read error: $e');
      return [];
    }
  }

  // ── DEBUG helper ───────────────────────────────────────────────────────────

  /// Call this from a debug button to verify data is actually being stored.
  Future<void> printDebugDump() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefKey);
    debugPrint('[Mood] LOCAL DUMP: $raw');

    final col = _moodLog;
    if (col != null) {
      final snap = await col.get();
      for (final d in snap.docs) {
        debugPrint('[Mood] FIRESTORE doc ${d.id}: ${d.data()}');
      }
    } else {
      debugPrint('[Mood] FIRESTORE: user not signed in');
    }
  }
}