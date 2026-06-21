import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MemoryEntry — a single piece of remembered information
// ─────────────────────────────────────────────────────────────────────────────
class MemoryEntry {
  final String id;
  final String category; // 'profile' | 'context' | 'preference'
  final String key;      // e.g. "name", "favorite color", "coding language"
  final String value;    // e.g. "Ali", "blue", "Flutter"
  final DateTime savedAt;
  final bool isPinned;   // pinned memories always injected into every prompt

  const MemoryEntry({
    required this.id,
    required this.category,
    required this.key,
    required this.value,
    required this.savedAt,
    this.isPinned = false,
  });

  MemoryEntry copyWith({
    String? id, String? category, String? key,
    String? value, DateTime? savedAt, bool? isPinned,
  }) => MemoryEntry(
    id:       id       ?? this.id,
    category: category ?? this.category,
    key:      key      ?? this.key,
    value:    value    ?? this.value,
    savedAt:  savedAt  ?? this.savedAt,
    isPinned: isPinned ?? this.isPinned,
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'category': category, 'key': key,
    'value': value, 'savedAt': savedAt.toIso8601String(), 'isPinned': isPinned,
  };

  factory MemoryEntry.fromJson(Map<String, dynamic> j) => MemoryEntry(
    id:       j['id']       as String,
    category: j['category'] as String,
    key:      j['key']      as String,
    value:    j['value']    as String,
    savedAt:  DateTime.parse(j['savedAt'] as String),
    isPinned: j['isPinned'] as bool? ?? false,
  );

  IconData get icon {
    switch (category) {
      case 'profile':    return Icons.person_outline;
      case 'preference': return Icons.favorite_outline;
      case 'context':    return Icons.history_edu_outlined;
      default:           return Icons.memory_outlined;
    }
  }

  Color get color {
    switch (category) {
      case 'profile':    return Colors.blue.shade300;
      case 'preference': return Colors.pink.shade300;
      case 'context':    return Colors.orange.shade300;
      default:           return Colors.grey.shade400;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// UserProfile — structured quick-access profile fields
// ─────────────────────────────────────────────────────────────────────────────
class UserProfile {
  final String name;
  final String preferredLanguage;
  final String occupation;
  final String interests;
  final String communicationStyle; // 'casual' | 'formal' | 'technical'

  const UserProfile({
    this.name               = '',
    this.preferredLanguage  = '',
    this.occupation         = '',
    this.interests          = '',
    this.communicationStyle = 'casual',
  });

  bool get isEmpty =>
      name.isEmpty && preferredLanguage.isEmpty &&
          occupation.isEmpty && interests.isEmpty;

  UserProfile copyWith({
    String? name, String? preferredLanguage,
    String? occupation, String? interests, String? communicationStyle,
  }) => UserProfile(
    name:               name               ?? this.name,
    preferredLanguage:  preferredLanguage  ?? this.preferredLanguage,
    occupation:         occupation         ?? this.occupation,
    interests:          interests          ?? this.interests,
    communicationStyle: communicationStyle ?? this.communicationStyle,
  );

  Map<String, dynamic> toJson() => {
    'name': name, 'preferredLanguage': preferredLanguage,
    'occupation': occupation, 'interests': interests,
    'communicationStyle': communicationStyle,
  };

  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
    name:               j['name']               as String? ?? '',
    preferredLanguage:  j['preferredLanguage']  as String? ?? '',
    occupation:         j['occupation']         as String? ?? '',
    interests:          j['interests']          as String? ?? '',
    communicationStyle: j['communicationStyle'] as String? ?? 'casual',
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// MemoryService  (ChangeNotifier so UI rebuilds on change)
// ─────────────────────────────────────────────────────────────────────────────
class MemoryService extends ChangeNotifier {
  static const _profileKey  = 'user_profile_v1';
  static const _memoriesKey = 'memory_entries_v1';
  static const int _maxContextMemories = 20; // oldest pruned beyond this

  UserProfile       _profile  = const UserProfile();
  List<MemoryEntry> _memories = [];

  UserProfile       get profile  => _profile;
  List<MemoryEntry> get memories => List.unmodifiable(_memories);

  List<MemoryEntry> get profileMemories    => _memories.where((m) => m.category == 'profile').toList();
  List<MemoryEntry> get preferenceMemories => _memories.where((m) => m.category == 'preference').toList();
  List<MemoryEntry> get contextMemories    => _memories.where((m) => m.category == 'context').toList();
  List<MemoryEntry> get pinnedMemories     => _memories.where((m) => m.isPinned).toList();

  int get totalCount => _memories.length;

  MemoryService() { _load(); }

  // ── LOAD ──────────────────────────────────────────────────────────────────
  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final profileRaw  = prefs.getString(_profileKey);
      final memoriesRaw = prefs.getString(_memoriesKey);

      if (profileRaw != null) {
        _profile = UserProfile.fromJson(
            Map<String, dynamic>.from(jsonDecode(profileRaw)));
      }
      if (memoriesRaw != null) {
        final List decoded = jsonDecode(memoriesRaw);
        _memories = decoded
            .map((e) => MemoryEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList()
          ..sort((a, b) => b.savedAt.compareTo(a.savedAt));
      }
      notifyListeners();
      debugPrint('[Memory] loaded: profile=${!_profile.isEmpty}, entries=${_memories.length}');
    } catch (e) {
      debugPrint('[Memory] load error: $e');
    }
  }

  Future<void> _saveProfile() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profileKey, jsonEncode(_profile.toJson()));
  }

  Future<void> _saveMemories() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_memoriesKey,
        jsonEncode(_memories.map((m) => m.toJson()).toList()));
  }

  // ── PUBLIC API ────────────────────────────────────────────────────────────

  Future<void> updateProfile(UserProfile profile) async {
    _profile = profile;
    await _saveProfile();
    notifyListeners();
    debugPrint('[Memory] profile saved');
  }

  Future<void> addMemory({
    required String category,
    required String key,
    required String value,
    bool isPinned = false,
  }) async {
    // Overwrite if same key + category already exists
    _memories.removeWhere(
            (m) => m.key.toLowerCase() == key.toLowerCase() && m.category == category);

    _memories.insert(0, MemoryEntry(
      id:       DateTime.now().millisecondsSinceEpoch.toString(),
      category: category,
      key:      key,
      value:    value,
      savedAt:  DateTime.now(),
      isPinned: isPinned,
    ));

    // Prune oldest non-pinned context entries
    final ctx = _memories.where((m) => m.category == 'context' && !m.isPinned).toList();
    if (ctx.length > _maxContextMemories) {
      final remove = ctx.sublist(_maxContextMemories).map((m) => m.id).toSet();
      _memories.removeWhere((m) => remove.contains(m.id));
    }

    await _saveMemories();
    notifyListeners();
    debugPrint('[Memory] added [$category] $key = $value');
  }

  Future<void> togglePin(String id) async {
    final idx = _memories.indexWhere((m) => m.id == id);
    if (idx == -1) return;
    _memories[idx] = _memories[idx].copyWith(isPinned: !_memories[idx].isPinned);
    await _saveMemories();
    notifyListeners();
  }

  Future<void> deleteMemory(String id) async {
    _memories.removeWhere((m) => m.id == id);
    await _saveMemories();
    notifyListeners();
  }

  Future<void> clearContextMemories() async {
    _memories.removeWhere((m) => m.category == 'context');
    await _saveMemories();
    notifyListeners();
  }

  Future<void> clearAll() async {
    _memories.clear();
    _profile = const UserProfile();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_profileKey);
    await prefs.remove(_memoriesKey);
    notifyListeners();
    debugPrint('[Memory] cleared all');
  }

  // ── BUILD SYSTEM PROMPT BLOCK ─────────────────────────────────────────────
  /// Returns a context block prepended to every Gemini call.
  /// Empty string if nothing is stored yet.
  String buildSystemContext() {
    final lines = <String>[];

    if (!_profile.isEmpty) {
      lines.add('## About the user');
      if (_profile.name.isNotEmpty)
        lines.add('- Name: ${_profile.name}');
      if (_profile.occupation.isNotEmpty)
        lines.add('- Occupation: ${_profile.occupation}');
      if (_profile.interests.isNotEmpty)
        lines.add('- Interests: ${_profile.interests}');
      if (_profile.preferredLanguage.isNotEmpty)
        lines.add('- Preferred reply language: ${_profile.preferredLanguage}');
      lines.add('- Communication style: ${_profile.communicationStyle}');
    }

    final important = _memories
        .where((m) => m.isPinned || m.category == 'preference')
        .toList();
    if (important.isNotEmpty) {
      lines.add('\n## Preferences & pinned facts');
      for (final m in important) {
        lines.add('- ${m.key}: ${m.value}');
      }
    }

    final ctx = contextMemories.take(5).toList();
    if (ctx.isNotEmpty) {
      lines.add('\n## Recent context');
      for (final m in ctx) {
        lines.add('- ${m.key}: ${m.value}');
      }
    }

    if (lines.isEmpty) return '';

    return '[MEMORY — use silently to personalise, do NOT repeat back]\n'
        '${lines.join('\n')}\n'
        '[END MEMORY]\n\n';
  }

  // ── AUTO-EXTRACT FROM USER MESSAGE ────────────────────────────────────────
  /// Detects basic facts (name, job, location, tech stack) automatically.
  Future<void> autoExtract(String message) async {
    final msg = message.toLowerCase().trim();

    // Name
    for (final pattern in [
      RegExp(r"my name is ([a-z]+)", caseSensitive: false),
      RegExp(r"i(?:'m| am) ([a-z]+)\b", caseSensitive: false),
      RegExp(r"call me ([a-z]+)", caseSensitive: false),
    ]) {
      final m = pattern.firstMatch(msg);
      if (m != null) {
        final name = _cap(m.group(1) ?? '');
        if (name.length > 1 && !_isStopWord(name)) {
          await addMemory(category: 'profile', key: 'name', value: name, isPinned: true);
          return;
        }
      }
    }

    // Occupation
    final jobPattern = RegExp(
      r"i(?:'m| am) a(?:n)? ([\w ]+"
      r"(?:developer|engineer|doctor|teacher|designer|student|manager|analyst|writer|artist))",
      caseSensitive: false,
    );
    final jobMatch = jobPattern.firstMatch(msg);
    if (jobMatch != null) {
      await addMemory(
          category: 'profile', key: 'occupation',
          value: _cap(jobMatch.group(1)?.trim() ?? ''));
      return;
    }

    // Tech preference
    final techPattern = RegExp(
        r"(?:i use|i prefer|i love|i work with|i code in) ([\w#+]+)",
        caseSensitive: false);
    final techMatch = techPattern.firstMatch(msg);
    if (techMatch != null) {
      final tech = techMatch.group(1) ?? '';
      if (_isTech(tech)) {
        await addMemory(
            category: 'preference',
            key:      'favorite technology',
            value:    _cap(tech));
        return;
      }
    }

    // Location
    final locPattern = RegExp(r"i(?:'m| am) from ([\w ]+)", caseSensitive: false);
    final locMatch = locPattern.firstMatch(msg);
    if (locMatch != null) {
      final loc = _cap(locMatch.group(1)?.trim() ?? '');
      if (loc.length > 2) {
        await addMemory(category: 'profile', key: 'location', value: loc);
      }
    }
  }

  String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  bool _isStopWord(String w) => {
    'a','an','the','is','am','are','was','were','not','just','also',
    'very','but','and','or','so','if','in','on','at','to','for',
  }.contains(w.toLowerCase());

  bool _isTech(String w) => {
    'flutter','dart','python','javascript','typescript','java','kotlin',
    'swift','react','vue','angular','node','firebase','c++','c#','rust',
    'go','ruby','php','sql','mongodb','django','laravel','spring',
  }.contains(w.toLowerCase());
}