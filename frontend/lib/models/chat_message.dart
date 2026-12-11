class ChatAttachment {
  final int id;
  final String name;
  final String type;
  final int size;
  final String url;

  ChatAttachment({
    required this.id,
    required this.name,
    required this.type,
    required this.size,
    required this.url,
  });

  bool get isImage => type.toLowerCase().startsWith('image/');
  bool get isAudio => type.toLowerCase().startsWith('audio/');

  String get extensionLabel {
    if (name.contains('.')) {
      return name.split('.').last.toUpperCase();
    }
    if (type.contains('/')) {
      return type.split('/').last.toUpperCase();
    }
    return 'FILE';
  }

  String get formattedSize {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).round()} KB';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  factory ChatAttachment.fromJson(Map<String, dynamic> json) {
    return ChatAttachment(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      name: json['name'] as String? ?? 'file',
      type: json['type'] as String? ?? 'application/octet-stream',
      size: json['size'] is int ? json['size'] : int.tryParse(json['size']?.toString() ?? '0') ?? 0,
      url: json['url'] as String? ?? '',
    );
  }
}

class ChatReaction {
  final String emoji;
  final int userId;
  final String userName;

  ChatReaction({
    required this.emoji,
    required this.userId,
    required this.userName,
  });

  factory ChatReaction.fromJson(Map<String, dynamic> json) {
    return ChatReaction(
      emoji: json['emoji'] as String? ?? '👍',
      userId: json['userId'] is int ? json['userId'] : int.tryParse(json['userId']?.toString() ?? '0') ?? 0,
      userName: json['userName'] as String? ?? 'Member',
    );
  }
}

class ChatReplyPreview {
  final int id;
  final String text;
  final String senderName;

  ChatReplyPreview({
    required this.id,
    required this.text,
    required this.senderName,
  });

  factory ChatReplyPreview.fromJson(Map<String, dynamic> json) {
    return ChatReplyPreview(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      text: json['text'] as String? ?? '',
      senderName: json['senderName'] as String? ?? 'Member',
    );
  }
}

class ChatMessage {
  final int id;
  final int conversationId;
  final int? senderId;
  final String? senderName;
  final String? senderEmail;
  final String? senderProfilePhotoUrl;
  final String? senderRole; // "PROVIDER" | "SEEKER"
  final String messageType; // "TEXT" | "FILE" | "SYSTEM"
  final String content;
  final bool edited;
  final DateTime? editedAt;
  final bool deletedForEveryone;
  final int? deletedByUserId;
  final String status; // "read" | "unread"
  final ChatReplyPreview? replyTo;
  final ChatAttachment? file;
  final List<ChatReaction> reactions;
  final DateTime createdAt;

  ChatMessage({
    required this.id,
    required this.conversationId,
    this.senderId,
    this.senderName,
    this.senderEmail,
    this.senderProfilePhotoUrl,
    this.senderRole,
    required this.messageType,
    required this.content,
    this.edited = false,
    this.editedAt,
    this.deletedForEveryone = false,
    this.deletedByUserId,
    this.status = 'unread',
    this.replyTo,
    this.file,
    this.reactions = const [],
    required this.createdAt,
  });

  bool get isSystem => messageType == 'SYSTEM';
  bool get isDeleted => deletedForEveryone;

  String deletedDisplayText(int currentUserId) {
    if (deletedByUserId == currentUserId) {
      return 'You deleted this message';
    }
    return 'This message was deleted';
  }

  ChatMessage copyWith({
    String? content,
    bool? edited,
    DateTime? editedAt,
    bool? deletedForEveryone,
    int? deletedByUserId,
    String? status,
    ChatReplyPreview? replyTo,
    ChatAttachment? file,
    List<ChatReaction>? reactions,
  }) {
    return ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      senderName: senderName,
      senderEmail: senderEmail,
      senderProfilePhotoUrl: senderProfilePhotoUrl,
      senderRole: senderRole,
      messageType: messageType,
      content: content ?? this.content,
      edited: edited ?? this.edited,
      editedAt: editedAt ?? this.editedAt,
      deletedForEveryone: deletedForEveryone ?? this.deletedForEveryone,
      deletedByUserId: deletedByUserId ?? this.deletedByUserId,
      status: status ?? this.status,
      replyTo: replyTo ?? this.replyTo,
      file: file ?? this.file,
      reactions: reactions ?? this.reactions,
      createdAt: createdAt,
    );
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] is int ? json['id'] : int.parse(json['id'].toString()),
      conversationId: json['conversationId'] is int
          ? json['conversationId']
          : int.parse(json['conversationId'].toString()),
      senderId: json['senderId'] != null
          ? (json['senderId'] is int
              ? json['senderId']
              : int.tryParse(json['senderId'].toString()))
          : null,
      senderName: json['senderName'] as String?,
      senderEmail: json['senderEmail'] as String?,
      senderProfilePhotoUrl: json['senderProfilePhotoUrl'] as String?,
      senderRole: json['senderRole'] as String?,
      messageType: json['messageType'] as String? ?? 'TEXT',
      content: json['content'] as String? ?? '',
      edited: json['edited'] as bool? ?? false,
      editedAt: json['editedAt'] != null
          ? DateTime.tryParse(json['editedAt'].toString())
          : null,
      deletedForEveryone: json['deletedForEveryone'] as bool? ?? false,
      deletedByUserId: json['deletedByUserId'] != null
          ? (json['deletedByUserId'] is int
              ? json['deletedByUserId']
              : int.tryParse(json['deletedByUserId'].toString()))
          : null,
      status: json['status'] as String? ?? 'unread',
      replyTo: json['replyTo'] != null
          ? ChatReplyPreview.fromJson(Map<String, dynamic>.from(json['replyTo']))
          : null,
      file: json['file'] != null
          ? ChatAttachment.fromJson(Map<String, dynamic>.from(json['file']))
          : null,
      reactions: json['reactions'] != null
          ? (json['reactions'] as List)
              .map((r) => ChatReaction.fromJson(Map<String, dynamic>.from(r)))
              .toList()
          : const [],
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'].toString())
          : DateTime.now(),
    );
  }
}
