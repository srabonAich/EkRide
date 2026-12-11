import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:stomp_dart_client/stomp_dart_client.dart';
import 'package:ekride_frontend/models/chat_message.dart';
import 'package:ekride_frontend/models/conversation.dart';

enum SocketConnectionState {
  connecting,
  connected,
  disconnected,
}

class ChatSocketEvent {
  final String eventType; // MESSAGE_CREATED, MESSAGE_EDITED, MESSAGE_DELETED, REACTION_UPDATED, MESSAGES_READ, PARTICIPANT_UPDATED
  final int conversationId;
  final ChatMessage? message;
  final List<Participant>? participants;
  final int? readByUserId;
  final int? readUpToMessageId;

  ChatSocketEvent({
    required this.eventType,
    required this.conversationId,
    this.message,
    this.participants,
    this.readByUserId,
    this.readUpToMessageId,
  });

  factory ChatSocketEvent.fromJson(Map<String, dynamic> json) {
    return ChatSocketEvent(
      eventType: json['eventType'] as String? ?? 'MESSAGE_CREATED',
      conversationId: json['conversationId'] is int
          ? json['conversationId']
          : int.tryParse(json['conversationId']?.toString() ?? '0') ?? 0,
      message: json['message'] != null
          ? ChatMessage.fromJson(Map<String, dynamic>.from(json['message']))
          : null,
      participants: json['participants'] != null
          ? (json['participants'] as List)
              .map((p) => Participant.fromJson(Map<String, dynamic>.from(p)))
              .toList()
          : null,
      readByUserId: json['readByUserId'] != null
          ? (json['readByUserId'] is int
              ? json['readByUserId']
              : int.tryParse(json['readByUserId'].toString()))
          : null,
      readUpToMessageId: json['readUpToMessageId'] != null
          ? (json['readUpToMessageId'] is int
              ? json['readUpToMessageId']
              : int.tryParse(json['readUpToMessageId'].toString()))
          : null,
    );
  }
}

class PresenceUpdateEvent {
  final int userId;
  final bool online;
  final DateTime lastSeenAt;

  PresenceUpdateEvent({
    required this.userId,
    required this.online,
    required this.lastSeenAt,
  });

  factory PresenceUpdateEvent.fromJson(Map<String, dynamic> json) {
    return PresenceUpdateEvent(
      userId: json['userId'] is int
          ? json['userId']
          : int.tryParse(json['userId']?.toString() ?? '0') ?? 0,
      online: json['online'] as bool? ?? false,
      lastSeenAt: json['lastSeenAt'] != null
          ? (DateTime.tryParse(json['lastSeenAt'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

class ChatSocketService {
  final String wsUrl;
  StompClient? _client;
  String? _token;

  final _connectionStateController =
      StreamController<SocketConnectionState>.broadcast();
  Stream<SocketConnectionState> get connectionState =>
      _connectionStateController.stream;

  SocketConnectionState _currentState = SocketConnectionState.disconnected;
  SocketConnectionState get currentState => _currentState;

  final Map<int, StompUnsubscribe> _activeSubscriptions = {};
  StompUnsubscribe? _presenceSubscription;

  final _eventController = StreamController<ChatSocketEvent>.broadcast();
  Stream<ChatSocketEvent> get events => _eventController.stream;

  final _presenceController = StreamController<PresenceUpdateEvent>.broadcast();
  Stream<PresenceUpdateEvent> get presenceEvents => _presenceController.stream;

  ChatSocketService({this.wsUrl = 'ws://localhost:8080/ws'});

  void updateToken(String? token) {
    _token = token;
    if (_token != null && _token!.isNotEmpty) {
      connect();
    } else {
      disconnect();
    }
  }

  void connect() {
    if (_token == null || _token!.isEmpty) return;
    if (_currentState == SocketConnectionState.connected ||
        _currentState == SocketConnectionState.connecting) {
      return;
    }

    _setState(SocketConnectionState.connecting);

    _client = StompClient(
      config: StompConfig(
        url: wsUrl,
        onConnect: _onConnect,
        beforeConnect: () async {
          debugPrint('[STOMP] Connecting to $wsUrl with JWT');
        },
        onWebSocketError: (dynamic error) {
          debugPrint('[STOMP] Error: $error');
          _setState(SocketConnectionState.disconnected);
        },
        stompConnectHeaders: {
          'Authorization': 'Bearer $_token',
        },
        webSocketConnectHeaders: {
          'Authorization': 'Bearer $_token',
        },
        onDisconnect: (frame) {
          debugPrint('[STOMP] Disconnected');
          _setState(SocketConnectionState.disconnected);
        },
        reconnectDelay: const Duration(seconds: 4),
      ),
    );

    _client?.activate();
  }

  void _onConnect(StompFrame frame) {
    debugPrint('[STOMP] Connected successfully');
    _setState(SocketConnectionState.connected);

    // Subscribe to presence updates
    _presenceSubscription?.call();
    _presenceSubscription = _client?.subscribe(
      destination: '/topic/presence',
      callback: (frame) {
        if (frame.body != null) {
          try {
            final data = jsonDecode(frame.body!);
            _presenceController.add(PresenceUpdateEvent.fromJson(Map<String, dynamic>.from(data)));
          } catch (_) {}
        }
      },
    );

    // Re-subscribe to conversations
    final pendingConvIds = List<int>.from(_activeSubscriptions.keys);
    _activeSubscriptions.clear();
    for (final convId in pendingConvIds) {
      subscribeToConversation(convId);
    }
  }

  void _setState(SocketConnectionState state) {
    _currentState = state;
    _connectionStateController.add(state);
  }

  void subscribeToConversation(int conversationId) {
    if (_activeSubscriptions.containsKey(conversationId)) return;
    if (_client == null || !_client!.connected) {
      _activeSubscriptions[conversationId] = ({unsubscribeHeaders}) {};
      return;
    }

    final unsubscribe = _client!.subscribe(
      destination: '/topic/conversations/$conversationId',
      callback: (frame) {
        if (frame.body != null) {
          try {
            final data = Map<String, dynamic>.from(jsonDecode(frame.body!));
            if (data.containsKey('eventType')) {
              _eventController.add(ChatSocketEvent.fromJson(data));
            } else {
              // Fallback for raw message dto
              final message = ChatMessage.fromJson(data);
              _eventController.add(ChatSocketEvent(
                eventType: 'MESSAGE_CREATED',
                conversationId: message.conversationId,
                message: message,
              ));
            }
          } catch (e) {
            debugPrint('[STOMP] Error parsing event: $e');
          }
        }
      },
    );
    _activeSubscriptions[conversationId] = unsubscribe;
  }

  void unsubscribeFromConversation(int conversationId) {
    final unSub = _activeSubscriptions.remove(conversationId);
    if (unSub != null) {
      try {
        unSub();
      } catch (_) {}
    }
  }

  bool sendMessage(int conversationId, String content, {int? replyToMessageId}) {
    if (_client == null || !_client!.connected) {
      return false;
    }

    _client!.send(
      destination: '/app/chat/$conversationId/send',
      body: jsonEncode({
        'content': content,
        if (replyToMessageId != null) 'replyToMessageId': replyToMessageId,
      }),
    );
    return true;
  }

  void sendMarkAsRead(int conversationId) {
    if (_client == null || !_client!.connected) return;
    _client!.send(
      destination: '/app/chat/$conversationId/read',
      body: '{}',
    );
  }

  void disconnect() {
    try {
      _presenceSubscription?.call();
    } catch (_) {}
    _presenceSubscription = null;

    _activeSubscriptions.forEach((_, unsub) {
      try {
        unsub();
      } catch (_) {}
    });
    _activeSubscriptions.clear();
    _client?.deactivate();
    _client = null;
    _setState(SocketConnectionState.disconnected);
  }

  void dispose() {
    disconnect();
    _connectionStateController.close();
    _eventController.close();
    _presenceController.close();
  }
}
