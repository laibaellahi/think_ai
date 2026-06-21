import '../model/message_model.dart';

class ChatSession {
  final String id;
  String title;
  final int createdAt;
  int updatedAt;
  List<MessageModel> messages;

  ChatSession({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    required this.messages,
  });

  factory ChatSession.fromJson(Map<String, dynamic> json) {
    return ChatSession(
      id: json['id'] ?? '',
      title: json['title'] ?? 'Chat',
      createdAt: json['createdAt'] ?? 0,
      updatedAt: json['updatedAt'] ?? 0,
      messages: (json['messages'] as List<dynamic>?)
          ?.map((e) => MessageModel.fromJson(
          Map<String, dynamic>.from(e)))
          .toList() ??
          [],
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'messages': messages.map((m) => m.toJson()).toList(),
  };

  /// Preview text (latest user message safely)
  String get preview {
    final userMsg = messages.lastWhere(
          (m) => m.sendId == 0,
      orElse: () => MessageModel(
        msg: 'No messages',
        sendAt: '0',
        sendId: 0,
      ),
    );

    final text = userMsg.msg ?? '';
    return text.length > 60 ? '${text.substring(0, 60)}…' : text;
  }
}