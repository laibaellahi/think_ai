import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:chat_bot_app/model/chat_session_model.dart';
import 'package:chat_bot_app/model/message_model.dart';

class FirestoreService {
  final _db = FirebaseFirestore.instance;

  String get _uid => FirebaseAuth.instance.currentUser!.uid;

  CollectionReference get _sessions =>
      _db.collection('users').doc(_uid).collection('sessions');

  // ── SAVE a full session ──────────────────────────
  Future<void> saveSession(ChatSession session) async {
    await _sessions.doc(session.id).set({
      'id': session.id,
      'title': session.title,
      'createdAt': session.createdAt,   // ✅ was 'preview' (wrong field)
      'updatedAt': session.updatedAt,
    });
  }

  // ── SAVE a single message inside a session ───────
  Future<void> saveMessage(String sessionId, MessageModel msg) async {
    await _sessions
        .doc(sessionId)
        .collection('messages')
        .doc(msg.msgId ?? DateTime.now().toIso8601String())
        .set({
      'msgId': msg.msgId,
      'msg': msg.msg,
      'sendId': msg.sendId,
      'sendAt': msg.sendAt,
      'isRead': msg.isRead ?? false,
    });
  }

  // ── LOAD all sessions for this user ─────────────
  Future<List<ChatSession>> loadSessions() async {
    final snapshot = await _sessions
        .orderBy('updatedAt', descending: true)
        .get();

    return snapshot.docs.map((doc) {
      final data = doc.data() as Map<String, dynamic>;
      return ChatSession(
        id: data['id'],
        title: data['title'],
        createdAt: data['createdAt'],   // ✅ replaces 'preview'
        messages: const [],             // ✅ required param — messages loaded separately
        updatedAt: data['updatedAt'],
      );
    }).toList();
  }

  // ── LOAD all messages for a session ─────────────
  Future<List<MessageModel>> loadMessages(String sessionId) async {
    final snapshot = await _sessions
        .doc(sessionId)
        .collection('messages')
        .orderBy('sendAt')
        .get();

    return snapshot.docs.map((doc) {
      final data = doc.data() as Map<String, dynamic>;
      return MessageModel(
        msgId: data['msgId'],
        msg: data['msg'],
        sendId: data['sendId'],
        sendAt: data['sendAt'],
        isRead: data['isRead'],
      );
    }).toList();
  }

  // ── DELETE a session and all its messages ────────
  Future<void> deleteSession(String sessionId) async {
    final messages = await _sessions
        .doc(sessionId)
        .collection('messages')
        .get();

    for (final msg in messages.docs) {
      await msg.reference.delete();
    }

    await _sessions.doc(sessionId).delete();
  }

  // ── DELETE all sessions for this user ────────────
  Future<void> clearAllHistory() async {
    final sessions = await _sessions.get();
    for (final session in sessions.docs) {
      await deleteSession(session.id);
    }
  }
}