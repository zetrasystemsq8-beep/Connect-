class ConversationSummary {
  const ConversationSummary({
    required this.id,
    required this.kind,
    required this.title,
    required this.unread,
    required this.memberCount,
    this.otherUserId,
    this.lastBody,
    this.lastAt,
    this.lastSenderId,
    this.otherAvatar,
  });

  final String id;
  final String kind; // direct | group
  final String title;
  final int unread;
  final int memberCount;
  final String? otherUserId;
  final String? lastBody;
  final DateTime? lastAt;
  final String? lastSenderId;
  final String? otherAvatar;

  bool get isGroup => kind == 'group';

  factory ConversationSummary.fromMap(Map<String, dynamic> m) =>
      ConversationSummary(
        id: m['conversation_id'] as String,
        kind: m['kind'] as String,
        title: (m['title'] as String?) ?? 'Conversation',
        otherUserId: m['other_user_id'] as String?,
        lastBody: m['last_body'] as String?,
        lastAt: m['last_at'] == null
            ? null
            : DateTime.parse(m['last_at'] as String).toLocal(),
        lastSenderId: m['last_sender_id'] as String?,
        otherAvatar: m['other_avatar'] as String?,
        unread: (m['unread_count'] as num).toInt(),
        memberCount: (m['member_count'] as num).toInt(),
      );
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.createdAt,
    this.body,
    this.attachmentPath,
    this.attachmentName,
    this.attachmentType,
    this.attachmentSize,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final DateTime createdAt;
  final String? body;
  final String? attachmentPath;
  final String? attachmentName;
  final String? attachmentType; // image | file
  final int? attachmentSize;

  bool get hasImage => attachmentPath != null && attachmentType == 'image';
  bool get hasFile => attachmentPath != null && attachmentType != 'image';

  factory ChatMessage.fromMap(Map<String, dynamic> m) => ChatMessage(
        id: m['id'] as String,
        conversationId: m['conversation_id'] as String,
        senderId: m['sender_id'] as String,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        body: m['body'] as String?,
        attachmentPath: m['attachment_path'] as String?,
        attachmentName: m['attachment_name'] as String?,
        attachmentType: m['attachment_type'] as String?,
        attachmentSize: (m['attachment_size'] as num?)?.toInt(),
      );
}

class Person {
  const Person({
    required this.id,
    required this.name,
    this.department,
    this.level,
  });

  final String id;
  final String name;
  final String? department;
  final int? level;

  String get subtitle => [
        if (department != null && department!.isNotEmpty) department!,
        if (level != null) '$level Level',
      ].join(' · ');

  factory Person.fromMap(Map<String, dynamic> m) => Person(
        id: m['user_id'] as String,
        name: m['full_name'] as String,
        department: m['department'] as String?,
        level: (m['level'] as num?)?.toInt(),
      );
}

class ChatMember {
  const ChatMember({required this.userId, required this.name, required this.role});

  final String userId;
  final String name;
  final String role;

  factory ChatMember.fromMap(Map<String, dynamic> m) => ChatMember(
        userId: m['user_id'] as String,
        name: (m['full_name'] as String?) ?? 'Student',
        role: (m['role'] as String?) ?? 'member',
      );
}
