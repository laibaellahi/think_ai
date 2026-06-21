import 'dart:convert';

import 'package:chat_bot_app/data/remote/api_helper.dart';
import 'package:chat_bot_app/services/firestore_service.dart';
import 'package:chat_bot_app/services/intent_service.dart';
import 'package:chat_bot_app/services/language_service.dart';
import 'package:chat_bot_app/services/memory_service.dart';         // ← MEMORY
import 'package:chat_bot_app/services/mood_analytics_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../model/chat_session_model.dart';
import '../model/gemini_response_model.dart';
import '../model/message_model.dart';

class MessageProvider extends ChangeNotifier {
  // ─── Services ─────────────────────────────────────────────────────────────
  final FirestoreService     _firestoreService = FirestoreService();
  final IntentService        _intentService    = IntentService();
  final LanguageService      _languageService  = LanguageService();
  final MoodAnalyticsService _moodService      = MoodAnalyticsService();

  // MemoryService is injected so the same instance is shared with the UI
  final MemoryService memoryService;

  MessageProvider({required this.memoryService}) {
    _loadSessions();
  }

  // ─── Intent badge ─────────────────────────────────────────────────────────
  ChatIntent? lastDetectedIntent;

  // ─── Sessions ─────────────────────────────────────────────────────────────
  List<ChatSession> sessions = [];
  ChatSession?      _activeSession;
  ChatSession?      get activeSession => _activeSession;

  bool isLoading = false;

  static const String _sessionsKey = 'chat_sessions';

  List<MessageModel> get listMessage => _activeSession?.messages ?? [];

  // ── Load / Save sessions ──────────────────────────────────────────────────
  Future<void> _loadSessions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw   = prefs.getString(_sessionsKey);
      if (raw != null) {
        final List decoded = jsonDecode(raw);
        sessions = decoded
            .map((e) => ChatSession.fromJson(e as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _saveSessions() async {
    try {
      final prefs   = await SharedPreferences.getInstance();
      final encoded = jsonEncode(sessions.map((s) => s.toJson()).toList());
      await prefs.setString(_sessionsKey, encoded);
    } catch (_) {}
  }

  // ── Firestore sync ────────────────────────────────────────────────────────
  Future<void> loadSessionsFromFirestore() async {
    try {
      final saved = await _firestoreService.loadSessions();
      if (saved.isNotEmpty) {
        final Map<String, ChatSession> merged = {
          for (var s in sessions) s.id: s,
          for (var s in saved)    s.id: s,
        };
        sessions = merged.values.toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        await _saveSessions();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Firestore load error: $e');
    }
  }

  // ── Session lifecycle ─────────────────────────────────────────────────────
  void startNewSession() {
    final now = DateTime.now().millisecondsSinceEpoch;
    _activeSession = ChatSession(
      id: now.toString(), title: 'New Chat',
      createdAt: now, updatedAt: now, messages: [],
    );
    lastDetectedIntent = null;
    notifyListeners();
  }

  void openSession(ChatSession session) {
    _activeSession     = session;
    lastDetectedIntent = null;
    notifyListeners();
  }

  Future<void> openSessionWithMessages(ChatSession session) async {
    _activeSession     = session;
    lastDetectedIntent = null;
    notifyListeners();
    try {
      final cloud = await _firestoreService.loadMessages(session.id);
      if (cloud.isNotEmpty) {
        _activeSession!.messages = cloud.reversed.toList();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Firestore message load error: $e');
    }
  }

  void closeActiveSession() {
    _activeSession     = null;
    lastDetectedIntent = null;
    notifyListeners();
  }

  Future<void> deleteSession(String sessionId) async {
    sessions.removeWhere((s) => s.id == sessionId);
    if (_activeSession?.id == sessionId) {
      _activeSession     = null;
      lastDetectedIntent = null;
    }
    await _saveSessions();
    notifyListeners();
    try {
      await _firestoreService.deleteSession(sessionId);
    } catch (e) {
      debugPrint('Firestore delete error: $e');
    }
  }

  Future<void> clearAllHistory() async {
    sessions.clear();
    _activeSession     = null;
    lastDetectedIntent = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionsKey);
    notifyListeners();
    try {
      await _firestoreService.clearAllHistory();
    } catch (e) {
      debugPrint('Firestore clearAll error: $e');
    }
  }

  Future<void> _saveMessageToFirestore(MessageModel msg) async {
    if (_activeSession == null) return;
    try {
      await _firestoreService.saveMessage(_activeSession!.id, msg);
      await _firestoreService.saveSession(_activeSession!);
    } catch (e) {
      debugPrint('Firestore saveMessage error: $e');
    }
  }

  // ── SEND MESSAGE ──────────────────────────────────────────────────────────
  Future<void> sendMessage({required String message}) async {
    if (_activeSession == null) startNewSession();

    // Set session title from first message
    if (_activeSession!.messages.isEmpty) {
      _activeSession!.title = message.length > 40
          ? '${message.substring(0, 40)}…'
          : message;
    }

    // Add user message
    final userMsg = MessageModel(
      msg:    message,
      sendAt: DateTime.now().millisecondsSinceEpoch.toString(),
      sendId: 0,
    );
    _activeSession!.messages.insert(0, userMsg);
    isLoading = true;
    notifyListeners();

    await _saveMessageToFirestore(userMsg);

    // ── ML Step 1: Auto-extract memories from user message ─────────────────
    // Fire-and-forget; never blocks the response
    memoryService.autoExtract(message).catchError(
          (e) => debugPrint('[Memory] autoExtract error: $e'),
    );

    try {
      // ── ML Step 2: Language detection ──────────────────────────────────────
      final langCode = await _languageService.detect(message);
      debugPrint('[ML] Language: $langCode');

      // ── ML Step 3: Intent detection ────────────────────────────────────────
      final intent = await _intentService.detect(message);
      lastDetectedIntent = intent;
      notifyListeners();
      debugPrint('[ML] Intent: ${intent.name}');

      // ── ML Step 4: Build enriched prompt ───────────────────────────────────
      //   Layer order:
      //   [Memory context] + [Intent system prompt] + [Language instruction] + [User message]
      final memoryContext  = memoryService.buildSystemContext();
      final intentPrompt   = IntentService.buildPrompt(intent, message);
      final localizedPrompt = LanguageService.buildLocalizedPrompt(
          langCode, intentPrompt);
      final finalPrompt    = '$memoryContext$localizedPrompt';

      debugPrint('[ML] Prompt built — memory=${memoryContext.isNotEmpty}, '
          'lang=$langCode, intent=${intent.name}');

      // ── Call Gemini ────────────────────────────────────────────────────────
      final mData = await ApiHelper().sendMsgApi(msg: finalPrompt);

      if (mData == null || mData is! Map<String, dynamic>) {
        throw Exception('Invalid response format from API');
      }

      final geminiResponse  = GeminiResponseModel.fromJson(mData);
      final candidates      = geminiResponse.candidates;
      if (candidates == null || candidates.isEmpty) {
        throw Exception('No response received. Please try again.');
      }
      final parts = candidates[0].content?.parts;
      if (parts == null || parts.isEmpty) {
        throw Exception('Empty response received. Please try again.');
      }

      final replyText = parts[0].text ?? 'No response text';

      // Add bot message
      final botMsg = MessageModel(
        msg:    replyText,
        sendAt: DateTime.now().millisecondsSinceEpoch.toString(),
        sendId: 1,
      );
      _activeSession!.messages.insert(0, botMsg);
      await _saveMessageToFirestore(botMsg);

      // ── ML Step 5: Record mood analytics ──────────────────────────────────
      _moodService.recordBotMessage(replyText).catchError(
            (e) => debugPrint('[ML] Mood error: $e'),
      );

      // ── ML Step 6: Save conversation context to memory ────────────────────
      // Stores a brief summary of this exchange so future chats stay coherent
      final shortInput = message.length > 80
          ? '${message.substring(0, 80)}…'
          : message;
      final shortReply = replyText.length > 120
          ? '${replyText.substring(0, 120)}…'
          : replyText;
      memoryService.addMemory(
        category: 'context',
        key:      'chat: $shortInput',
        value:    shortReply,
      ).catchError((e) => debugPrint('[Memory] context save error: $e'));

    } catch (e) {
      // ── Error handling ─────────────────────────────────────────────────────
      String errorText = 'Something went wrong. Please try again.';
      final err = e.toString();
      if (err.contains('403') || err.contains('API key')) {
        errorText = 'API key error. Please check your .env file.';
      } else if (err.contains('SocketException') ||
          err.contains('network')    ||
          err.contains('connection')) {
        errorText = 'No internet connection. Please check your network.';
      } else if (err.contains('429')) {
        errorText = 'Too many requests. Please wait a moment and try again.';
      }
      _activeSession!.messages.insert(0, MessageModel(
        msg:    errorText,
        sendAt: DateTime.now().millisecondsSinceEpoch.toString(),
        sendId: 1,
      ));

    } finally {
      isLoading = false;
      if (_activeSession != null) {
        _activeSession!.updatedAt = DateTime.now().millisecondsSinceEpoch;
        final idx = sessions.indexWhere((s) => s.id == _activeSession!.id);
        if (idx == -1) {
          sessions.insert(0, _activeSession!);
        } else {
          sessions[idx] = _activeSession!;
          sessions.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        }
        await _saveSessions();
        try {
          await _firestoreService.saveSession(_activeSession!);
        } catch (e) {
          debugPrint('Firestore session save error: $e');
        }
      }
      notifyListeners();
    }
  }

  List<MessageModel> fetchAllMessage() => listMessage;

  void updateMessageRead(int index) {
    if (_activeSession != null &&
        index >= 0 &&
        index < _activeSession!.messages.length) {
      _activeSession!.messages[index].isRead = true;
      notifyListeners();
    }
  }
}