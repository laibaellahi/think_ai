class MessageModel {
  String? msgId;
  String? msg;
  int? sendId;

  /// sendId: 0 = User, 1 = Bot
  String? sendAt;
  bool? isRead;

  MessageModel({
    this.msgId,
    required this.msg,
    required this.sendAt,
    required this.sendId,
    this.isRead = false,
  });

  factory MessageModel.fromJson(Map<String, dynamic> json) {
    return MessageModel(
      msgId: json['msgId'] as String?,
      msg: json['msg'] as String?,
      sendId: json['sendId'] as int?,
      sendAt: json['sendAt'] as String?,
      isRead: json['isRead'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'msgId': msgId,
    'msg': msg,
    'sendId': sendId,
    'sendAt': sendAt,
    'isRead': isRead,
  };
}