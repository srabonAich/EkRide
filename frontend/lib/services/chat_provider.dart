import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:ekride_frontend/models/chat_message.dart';
import 'package:ekride_frontend/models/conversation.dart';
import 'package:ekride_frontend/services/api_service.dart';
import 'package:ekride_frontend/services/chat_socket_service.dart';

class ChatProvider extends ChangeNotifier {
  final ApiService apiService;
  final ChatSocketService socketService;

  int _currentUserId = 0;
  List<ConversationSummary> _conversations = [];
  ConversationSummary? _activeConversation;
  List<ChatMessage> _activeMessages = [];

  bool _isLoadingConversations = false;
  bool _isLoadingMessages = false;
  bool _isSending = false;
  bool _isUploading = false;
  String? _errorMessage;

  StreamSubscription<ChatSocketEvent>? _socketSubscription;
  StreamSubscription<PresenceUpdateEvent>? _presenceSubscription;
  StreamSubscription<SocketConnectionState>? _stateSubscription;
  SocketConnectionState _connectionState = SocketConnectionState.disconnected;

  ChatProvider({
    required this.apiService,
    required this.socketService,
  }) {
    _stateSubscription = socketService.connectionState.listen((state) {
      _connectionState = state;
      notifyListeners();
    });

    _socketSubscription = socketService.events.listen(_onSocketEvent);
    _presenceSubscription = socketService.presenceEvents.listen(_onPresenceEvent);
  }

  List<ConversationSummary> get conversations => _conversations;
  ConversationSummary? get activeConversation => _activeConversation;
  List<ChatMessage> get activeMessages => _activeMessages;
  bool get isLoadingConversations => _isLoadingConversations;
  bool get isLoadingMessages => _isLoadingMessages;
  bool get isSending => _isSending;
  bool get isUploading => _isUploading;
  String? get errorMessage => _errorMessage;
  SocketConnectionState get connectionState => _connectionState;

  int get totalUnreadCount {
    int sum = 0;
    for (final c in _conversations) {
      sum += c.unreadCount;
    }
    return sum;
  }

  String resolveAttachmentUrl(String url, {bool download = false}) {
    return apiService.resolveAttachmentUrl(url, download: download);
  }

  void updateAuth(String? token, int? userId) {
    _currentUserId = userId ?? 0;
    socketService.updateToken(token);
    if (token != null && token.isNotEmpty) {
      loadConversations();
    } else {
      _conversations = [];
      _activeConversation = null;
      _activeMessages = [];
      notifyListeners();
    }
  }

  Future<void> loadConversations({bool silent = false}) async {
    if (!silent) {
      _isLoadingConversations = true;
      _errorMessage = null;
      notifyListeners();
    }

    try {
      final list = await apiService.getConversations();
      list.sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
      _conversations = list;

      // Subscribe to all user's conversations for real-time badges & updates
      for (final c in _conversations) {
        socketService.subscribeToConversation(c.id);
      }

      if (_activeConversation != null) {
        final matchIdx = _conversations.indexWhere((c) => c.id == _activeConversation!.id);
        if (matchIdx >= 0) {
          _activeConversation = _conversations[matchIdx];
        }
      }

      _isLoadingConversations = false;
      notifyListeners();
    } catch (e) {
      if (!silent) {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      }
      _isLoadingConversations = false;
      notifyListeners();
    }
  }

  Future<void> selectConversation(ConversationSummary summary) async {
    _activeConversation = summary;
    _activeMessages = [];
    _isLoadingMessages = true;
    _errorMessage = null;
    notifyListeners();

    socketService.subscribeToConversation(summary.id);
    unawaited(loadConversations(silent: true));

    try {
      final history = await apiService.getMessages(summary.id);
      _activeMessages = history;
      _isLoadingMessages = false;
      notifyListeners();

      await markAsRead(summary.id);
    } catch (e) {
      _isLoadingMessages = false;
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
    }
  }

  Future<void> openConversationByRide(int rideId) async {
    _isLoadingConversations = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final summary = await apiService.getConversationByRide(rideId);
      final existingIndex = _conversations.indexWhere((c) => c.id == summary.id);
      if (existingIndex >= 0) {
        _conversations[existingIndex] = summary;
      } else {
        _conversations.insert(0, summary);
      }
      _isLoadingConversations = false;
      await selectConversation(summary);
    } catch (e) {
      _isLoadingConversations = false;
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
    }
  }

  Future<bool> sendMessage(String content, {int? replyToMessageId}) async {
    if (_activeConversation == null) return false;
    final trimmed = content.trim();
    if (trimmed.isEmpty) return false;

    _isSending = true;
    notifyListeners();

    final convId = _activeConversation!.id;
    final sentViaSocket = socketService.sendMessage(
      convId,
      trimmed,
      replyToMessageId: replyToMessageId,
    );

    if (!sentViaSocket) {
      try {
        final newMsg = await apiService.sendMessageRest(
          convId,
          trimmed,
          replyToMessageId: replyToMessageId,
        );
        _upsertMessage(newMsg);
        _updateConversationLastMessage(convId, newMsg);
        _isSending = false;
        notifyListeners();
        return true;
      } catch (e) {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
        _isSending = false;
        notifyListeners();
        return false;
      }
    }

    _isSending = false;
    notifyListeners();
    return true;
  }

  Future<bool> sendAttachment(
    Uint8List bytes,
    String fileName,
    String mimeType, {
    String? caption,
    int? replyToMessageId,
  }) async {
    if (_activeConversation == null) return false;
    _isUploading = true;
    _errorMessage = null;
    notifyListeners();

    final convId = _activeConversation!.id;
    try {
      final msg = await apiService.uploadAttachment(
        convId,
        bytes,
        fileName,
        mimeType,
        caption: caption,
        replyToMessageId: replyToMessageId,
      );
      _upsertMessage(msg);
      _updateConversationLastMessage(convId, msg);
      _isUploading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isUploading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> editMessage(int messageId, String newContent) async {
    if (_activeConversation == null) return false;
    final convId = _activeConversation!.id;
    try {
      final updated = await apiService.editMessage(convId, messageId, newContent.trim());
      _upsertMessage(updated);
      _updateConversationMessageInPreview(convId, updated);
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<void> deleteForMe(int messageId) async {
    if (_activeConversation == null) return;
    final convId = _activeConversation!.id;
    try {
      await apiService.deleteMessage(convId, messageId, forEveryone: false);
      _activeMessages.removeWhere((m) => m.id == messageId);

      // Refresh preview for active conversation
      final idx = _conversations.indexWhere((c) => c.id == convId);
      if (idx >= 0) {
        final newLast = _activeMessages.isNotEmpty ? _activeMessages.last : null;
        _conversations[idx] = _conversations[idx].copyWith(
          lastMessage: newLast,
          clearLastMessage: newLast == null,
        );
        if (_activeConversation?.id == convId) {
          _activeConversation = _conversations[idx];
        }
      }
      notifyListeners();
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
    }
  }

  Future<void> deleteForEveryone(int messageId) async {
    if (_activeConversation == null) return;
    final convId = _activeConversation!.id;
    try {
      final deleted = await apiService.deleteMessage(convId, messageId, forEveryone: true);
      if (deleted != null) {
        _upsertMessage(deleted);
        _updateConversationMessageInPreview(convId, deleted);
      }
      notifyListeners();
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
    }
  }

  Future<void> toggleReaction(int messageId, String emoji) async {
    if (_activeConversation == null) return;
    final convId = _activeConversation!.id;
    try {
      final updated = await apiService.toggleReaction(convId, messageId, emoji);
      _upsertMessage(updated);
      notifyListeners();
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
    }
  }

  Future<void> removeReaction(int messageId) async {
    if (_activeConversation == null) return;
    final convId = _activeConversation!.id;
    try {
      final updated = await apiService.removeReaction(convId, messageId);
      _upsertMessage(updated);
      notifyListeners();
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
    }
  }

  Future<void> markAsRead(int conversationId) async {
    final idx = _conversations.indexWhere((c) => c.id == conversationId);
    if (idx >= 0) {
      _conversations[idx] = _conversations[idx].copyWith(unreadCount: 0);
      if (_activeConversation?.id == conversationId) {
        _activeConversation = _conversations[idx];
      }
      notifyListeners();
    }
    try {
      await apiService.markAsRead(conversationId);
    } catch (_) {}
  }

  void _onSocketEvent(ChatSocketEvent event) {
    final convId = event.conversationId;

    switch (event.eventType) {
      case 'MESSAGE_CREATED':
        final msg = event.message;
        if (msg == null) return;
        if (_activeConversation != null && _activeConversation!.id == convId) {
          _upsertMessage(msg);
          if (msg.senderId != _currentUserId) {
            markAsRead(convId);
          }
        }
        _updateConversationLastMessage(convId, msg);
        break;

      case 'MESSAGE_EDITED':
      case 'MESSAGE_DELETED':
      case 'REACTION_UPDATED':
        final msg = event.message;
        if (msg == null) return;
        if (_activeConversation != null && _activeConversation!.id == convId) {
          _upsertMessage(msg);
        }
        _updateConversationMessageInPreview(convId, msg);
        break;

      case 'MESSAGES_READ':
        if (event.readByUserId != null && event.readByUserId != _currentUserId) {
          final upTo = event.readUpToMessageId ?? 0;
          if (_activeConversation != null && _activeConversation!.id == convId) {
            _activeMessages = _activeMessages.map((m) {
              if (m.senderId == _currentUserId && m.id <= upTo && m.status != 'read') {
                return m.copyWith(status: 'read');
              }
              return m;
            }).toList();
          }
          final idx = _conversations.indexWhere((c) => c.id == convId);
          if (idx >= 0 && _conversations[idx].lastMessage != null) {
            final last = _conversations[idx].lastMessage!;
            if (last.senderId == _currentUserId && last.id <= upTo) {
              _conversations[idx] = _conversations[idx].copyWith(
                lastMessage: last.copyWith(status: 'read'),
              );
            }
          }
        }
        break;

      case 'PARTICIPANT_UPDATED':
        if (event.participants != null && event.participants!.isNotEmpty) {
          final idx = _conversations.indexWhere((c) => c.id == convId);
          if (idx >= 0) {
            _conversations[idx] = _conversations[idx].copyWith(
              participants: event.participants,
            );
            if (_activeConversation?.id == convId) {
              _activeConversation = _conversations[idx];
            }
          }
        }
        loadConversations(silent: true);
        break;
    }

    notifyListeners();
  }

  void _onPresenceEvent(PresenceUpdateEvent evt) {
    bool changed = false;
    final updatedList = <ConversationSummary>[];
    for (final c in _conversations) {
      final hasUser = c.participants.any((p) => p.userId == evt.userId);
      if (hasUser) {
        changed = true;
        final updatedParts = c.participants.map((p) {
          if (p.userId == evt.userId) {
            return p.copyWith(online: evt.online, lastSeenAt: evt.lastSeenAt);
          }
          return p;
        }).toList();
        final updatedConv = c.copyWith(participants: updatedParts);
        updatedList.add(updatedConv);
        if (_activeConversation?.id == c.id) {
          _activeConversation = updatedConv;
        }
      } else {
        updatedList.add(c);
      }
    }
    if (changed) {
      _conversations = updatedList;
      notifyListeners();
    }
  }

  void _upsertMessage(ChatMessage message) {
    final idx = _activeMessages.indexWhere((m) => m.id == message.id);
    if (idx >= 0) {
      _activeMessages[idx] = message;
    } else {
      _activeMessages.add(message);
    }
  }

  void _updateConversationLastMessage(int convId, ChatMessage message) {
    final idx = _conversations.indexWhere((c) => c.id == convId);
    if (idx >= 0) {
      final old = _conversations.removeAt(idx);
      final isCurrentActive = _activeConversation?.id == convId;
      final isFromMe = message.senderId == _currentUserId;

      final updated = old.copyWith(
        lastMessageAt: message.createdAt,
        unreadCount: (isCurrentActive || isFromMe) ? 0 : old.unreadCount + 1,
        lastMessage: message,
      );
      _conversations.insert(0, updated);
      if (isCurrentActive) {
        _activeConversation = updated;
      }
    } else {
      loadConversations();
    }
  }

  void _updateConversationMessageInPreview(int convId, ChatMessage message) {
    final idx = _conversations.indexWhere((c) => c.id == convId);
    if (idx >= 0) {
      final old = _conversations[idx];
      if (old.lastMessage != null && old.lastMessage!.id == message.id) {
        final updated = old.copyWith(lastMessage: message);
        _conversations[idx] = updated;
        if (_activeConversation?.id == convId) {
          _activeConversation = updated;
        }
      }
    }
  }

  void clearActiveConversation() {
    _activeConversation = null;
    _activeMessages = [];
    notifyListeners();
  }

  @override
  void dispose() {
    _socketSubscription?.cancel();
    _presenceSubscription?.cancel();
    _stateSubscription?.cancel();
    socketService.dispose();
    super.dispose();
  }
}
