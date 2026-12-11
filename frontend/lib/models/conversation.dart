import 'chat_message.dart';

class Participant {
  final int userId;
  final String fullName;
  final String? email;
  final String? phone;
  final String? university;
  final String? studentId;
  final double rating;
  final String? avatarUrl;
  final String? profilePhotoUrl;
  final bool online;
  final DateTime? lastSeenAt;
  final String role; // "PROVIDER" | "SEEKER"
  final DateTime joinedAt;
  final DateTime? leftAt;
  final int? lastReadMessageId;
  final bool active;

  Participant({
    required this.userId,
    required this.fullName,
    this.email,
    this.phone,
    this.university,
    this.studentId,
    this.rating = 5.0,
    this.avatarUrl,
    this.profilePhotoUrl,
    this.online = false,
    this.lastSeenAt,
    required this.role,
    required this.joinedAt,
    this.leftAt,
    this.lastReadMessageId,
    required this.active,
  });

  String? get effectivePhotoUrl {
    if (profilePhotoUrl != null && profilePhotoUrl!.trim().isNotEmpty) {
      return profilePhotoUrl;
    }
    if (avatarUrl != null && avatarUrl!.trim().isNotEmpty) {
      return avatarUrl;
    }
    return null;
  }

  String get lastSeenFormatted {
    if (online) return 'Online';
    if (lastSeenAt == null) return 'recently';
    final diff = DateTime.now().difference(lastSeenAt!.toLocal());
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  Participant copyWith({
    bool? online,
    DateTime? lastSeenAt,
    int? lastReadMessageId,
  }) {
    return Participant(
      userId: userId,
      fullName: fullName,
      email: email,
      phone: phone,
      university: university,
      studentId: studentId,
      rating: rating,
      avatarUrl: avatarUrl,
      profilePhotoUrl: profilePhotoUrl,
      online: online ?? this.online,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      role: role,
      joinedAt: joinedAt,
      leftAt: leftAt,
      lastReadMessageId: lastReadMessageId ?? this.lastReadMessageId,
      active: active,
    );
  }

  factory Participant.fromJson(Map<String, dynamic> json) {
    return Participant(
      userId: json['userId'] is int
          ? json['userId']
          : int.parse(json['userId'].toString()),
      fullName: json['fullName'] as String? ?? 'Student',
      email: json['email'] as String?,
      phone: json['phone'] as String?,
      university: json['university'] as String?,
      studentId: json['studentId'] as String?,
      rating: json['rating'] != null ? (json['rating'] as num).toDouble() : 5.0,
      avatarUrl: json['avatarUrl'] as String?,
      profilePhotoUrl: (json['profilePhotoUrl'] as String?) ?? (json['avatarUrl'] as String?),
      online: json['online'] as bool? ?? false,
      lastSeenAt: json['lastSeenAt'] != null
          ? DateTime.tryParse(json['lastSeenAt'].toString())
          : null,
      role: json['role'] as String? ?? 'SEEKER',
      joinedAt: json['joinedAt'] != null
          ? DateTime.parse(json['joinedAt'].toString())
          : DateTime.now(),
      leftAt: json['leftAt'] != null
          ? DateTime.parse(json['leftAt'].toString())
          : null,
      lastReadMessageId: json['lastReadMessageId'] != null
          ? (json['lastReadMessageId'] is int
              ? json['lastReadMessageId']
              : int.tryParse(json['lastReadMessageId'].toString()))
          : null,
      active: json['active'] as bool? ?? true,
    );
  }
}

class RideContext {
  final int rideId;
  final String originAddress;
  final String destinationAddress;
  final int totalSeats;
  final int availableSeats;
  final int occupiedSeats;
  final String rideStatus;
  final String vehicleType; // "BIKE" | "CNG" | "CAR" | "MPV"
  final double estimatedTotalFare;

  RideContext({
    required this.rideId,
    required this.originAddress,
    required this.destinationAddress,
    required this.totalSeats,
    required this.availableSeats,
    required this.occupiedSeats,
    required this.rideStatus,
    required this.vehicleType,
    required this.estimatedTotalFare,
  });

  factory RideContext.fromJson(Map<String, dynamic> json) {
    return RideContext(
      rideId: json['rideId'] is int
          ? json['rideId']
          : int.parse(json['rideId'].toString()),
      originAddress: json['originAddress'] as String? ?? '',
      destinationAddress: json['destinationAddress'] as String? ?? '',
      totalSeats: json['totalSeats'] as int? ?? 4,
      availableSeats: json['availableSeats'] as int? ?? 0,
      occupiedSeats: json['occupiedSeats'] as int? ?? 1,
      rideStatus: json['rideStatus'] as String? ?? 'REQUESTED',
      vehicleType: json['vehicleType'] as String? ?? 'CAR',
      estimatedTotalFare: json['estimatedTotalFare'] != null
          ? (json['estimatedTotalFare'] as num).toDouble()
          : 0.0,
    );
  }
}

class ConversationSummary {
  final int id;
  final int rideId;
  final String? title;
  final String type; // Always "GROUP"
  final String status; // "ACTIVE" | "ARCHIVED"
  final DateTime lastMessageAt;
  final int unreadCount;
  final ChatMessage? lastMessage;
  final RideContext? rideContext;
  final List<Participant> participants;

  ConversationSummary({
    required this.id,
    required this.rideId,
    this.title,
    this.type = 'GROUP',
    required this.status,
    required this.lastMessageAt,
    required this.unreadCount,
    this.lastMessage,
    this.rideContext,
    required this.participants,
  });

  bool get isGroup => true;

  List<Participant> get activeParticipants =>
      participants.where((p) => p.active).toList();

  bool hasAnyOtherOnline(int currentUserId) =>
      activeParticipants.any((p) => p.userId != currentUserId && p.online);

  int onlineCount(int currentUserId) =>
      activeParticipants.where((p) => p.userId != currentUserId && p.online).length;

  String getTitle(int currentUserId) {
    if (title != null && title!.trim().isNotEmpty) {
      return title!;
    }
    if (rideContext != null && rideContext!.originAddress.isNotEmpty) {
      final originShort = rideContext!.originAddress.split(',').first.trim();
      final destShort = rideContext!.destinationAddress.split(',').first.trim();
      return '$originShort → $destShort';
    }
    return 'Ride Group #$rideId';
  }

  String membersSubtitle(int currentUserId) {
    final active = activeParticipants;
    final names = active.map((p) {
      if (p.userId == currentUserId) return 'You';
      return p.fullName.split(' ').first;
    }).toList();
    final onlineOthers = onlineCount(currentUserId);
    final base = names.isEmpty ? 'Group' : names.join(', ');
    if (onlineOthers > 0) {
      return '$base • $onlineOthers online';
    }
    return '$base • ${active.length} members';
  }

  ConversationSummary copyWith({
    DateTime? lastMessageAt,
    int? unreadCount,
    ChatMessage? lastMessage,
    bool clearLastMessage = false,
    List<Participant>? participants,
  }) {
    return ConversationSummary(
      id: id,
      rideId: rideId,
      title: title,
      type: 'GROUP',
      status: status,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      unreadCount: unreadCount ?? this.unreadCount,
      lastMessage: clearLastMessage ? null : (lastMessage ?? this.lastMessage),
      rideContext: rideContext,
      participants: participants ?? this.participants,
    );
  }

  factory ConversationSummary.fromJson(Map<String, dynamic> json) {
    return ConversationSummary(
      id: json['id'] is int
          ? json['id']
          : int.parse(json['id'].toString()),
      rideId: json['rideId'] is int
          ? json['rideId']
          : int.parse(json['rideId'].toString()),
      title: json['title'] as String?,
      type: 'GROUP',
      status: json['status'] as String? ?? 'ACTIVE',
      lastMessageAt: json['lastMessageAt'] != null
          ? DateTime.parse(json['lastMessageAt'].toString())
          : DateTime.now(),
      unreadCount: json['unreadCount'] is int
          ? json['unreadCount']
          : int.tryParse(json['unreadCount']?.toString() ?? '0') ?? 0,
      lastMessage: json['lastMessage'] != null
          ? ChatMessage.fromJson(Map<String, dynamic>.from(json['lastMessage']))
          : null,
      rideContext: json['rideContext'] != null
          ? RideContext.fromJson(Map<String, dynamic>.from(json['rideContext']))
          : null,
      participants: json['participants'] != null
          ? (json['participants'] as List)
              .map((p) => Participant.fromJson(Map<String, dynamic>.from(p)))
              .toList()
          : [],
    );
  }
}
