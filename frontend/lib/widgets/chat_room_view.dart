import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:ekride_frontend/models/chat_message.dart';
import 'package:ekride_frontend/models/conversation.dart';
import 'package:ekride_frontend/services/chat_provider.dart';
import 'package:ekride_frontend/services/chat_socket_service.dart';
import 'package:ekride_frontend/services/web_chat_helpers.dart';
import 'package:ekride_frontend/widgets/chat_emoji_picker.dart';
import 'package:ekride_frontend/widgets/chat_wallpaper_painter.dart';

class ChatRoomView extends StatefulWidget {
  final ConversationSummary conversation;
  final int currentUserId;
  final bool isDark;
  final bool isMobile;
  final VoidCallback? onBack;
  final VoidCallback onToggleGroupInfo;
  final VoidCallback onToggleTheme;
  final void Function(ChatAttachment attachment) onOpenImageModal;

  const ChatRoomView({
    super.key,
    required this.conversation,
    required this.currentUserId,
    required this.isDark,
    required this.isMobile,
    this.onBack,
    required this.onToggleGroupInfo,
    required this.onToggleTheme,
    required this.onOpenImageModal,
  });

  @override
  State<ChatRoomView> createState() => _ChatRoomViewState();
}

class _ChatRoomViewState extends State<ChatRoomView> {
  final TextEditingController _textController = TextEditingController();
  final TextEditingController _inChatSearchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late final FocusNode _inputFocusNode;

  final Map<int, GlobalKey> _messageKeys = {};
  final Set<int> _seenMessageIds = {};

  bool _needsInitialScrollToBottom = true;
  bool _wasLoadingMessages = false;
  bool _userHasScrolledUp = false;
  bool _suppressAnimationsForInitialBatch = true;
  int _lastRenderedMessageCount = 0;
  int? _lastRenderedLastMessageId;
  DateTime? _initialScrollSettleDeadline;

  ChatMessage? _replyingTo;
  ChatMessage? _editingMessage;

  bool _showEmojiPicker = false;
  bool _showAttachmentMenu = false;
  bool _showInChatSearch = false;
  String _inChatSearchQuery = '';
  int _activeSearchMatchIdx = 0;

  // Floating Context Menu state
  ChatMessage? _menuMessage;
  Offset? _menuAnchorOffset;
  bool _showReactionEmojiPicker = false;

  // Hovered message for quick action chevron
  int? _hoveredMessageId;

  // Voice recording & playback
  final WebVoiceRecorder _voiceRecorder = WebVoiceRecorder();
  final WebAudioController _audioController = WebAudioController();
  bool _isRecordingVoice = false;
  int _recordingSeconds = 0;
  Timer? _recordingTimer;
  int? _playingAudioMessageId;
  double _audioProgress = 0.0;

  static const List<String> _commonReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];
  static const List<Color> _senderPalette = [
    Color(0xFF00A884),
    Color(0xFF34B7F1),
    Color(0xFFE542A3),
    Color(0xFFF59E0B),
    Color(0xFF8B5CF6),
    Color(0xFFEF4444),
  ];

  @override
  void initState() {
    super.initState();
    _inputFocusNode = FocusNode(
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.enter &&
            !HardwareKeyboard.instance.isShiftPressed) {
          _handleSendOrSaveEdit();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
    );
    _inputFocusNode.addListener(() {
      if (mounted) setState(() {});
    });
    _textController.addListener(() {
      if (mounted) setState(() {});
    });
    _scrollController.addListener(_onScrollChanged);
    _resetScrollStateForNewConversation();
  }

  @override
  void didUpdateWidget(covariant ChatRoomView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversation.id != widget.conversation.id) {
      _resetComposerState();
      _seenMessageIds.clear();
      _messageKeys.clear();
      _resetScrollStateForNewConversation();
    }
  }

  void _resetScrollStateForNewConversation() {
    _needsInitialScrollToBottom = true;
    _wasLoadingMessages = false;
    _userHasScrolledUp = false;
    _suppressAnimationsForInitialBatch = true;
    _lastRenderedMessageCount = 0;
    _lastRenderedLastMessageId = null;
    _initialScrollSettleDeadline = null;
  }

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    _userHasScrolledUp = (pos.maxScrollExtent - pos.pixels) > 120.0;
  }

  void _performInitialScrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_userHasScrolledUp) {
        _scrollToBottom(jump: true);
      }
      _suppressAnimationsForInitialBatch = false;
    });
    Future.delayed(const Duration(milliseconds: 120), () {
      if (!mounted || _userHasScrolledUp) return;
      final deadline = _initialScrollSettleDeadline;
      if (deadline != null && DateTime.now().isBefore(deadline)) {
        _scrollToBottom(jump: true);
      }
    });
  }

  void _nudgeBottomDuringInitialSettle() {
    final deadline = _initialScrollSettleDeadline;
    if (_userHasScrolledUp || deadline == null || !DateTime.now().isBefore(deadline)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _userHasScrolledUp) return;
      final d = _initialScrollSettleDeadline;
      if (d != null && DateTime.now().isBefore(d)) {
        _scrollToBottom(jump: true);
      }
    });
  }

  void _resetComposerState() {
    _replyingTo = null;
    _editingMessage = null;
    _showEmojiPicker = false;
    _showAttachmentMenu = false;
    _menuMessage = null;
    _showReactionEmojiPicker = false;
    _showInChatSearch = false;
    _inChatSearchQuery = '';
    _inChatSearchController.clear();
    _textController.clear();
  }

  @override
  void dispose() {
    _recordingTimer?.cancel();
    _voiceRecorder.cancel();
    _audioController.stop();
    _textController.dispose();
    _inChatSearchController.dispose();
    _scrollController.removeListener(_onScrollChanged);
    _scrollController.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  void _scrollToBottom({bool jump = false}) {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    if (jump) {
      _scrollController.jumpTo(max);
    } else {
      _scrollController.animateTo(
        max,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    }
  }

  void _scrollToMessage(int messageId) {
    final key = _messageKeys[messageId];
    if (key?.currentContext != null) {
      Scrollable.ensureVisible(
        key!.currentContext!,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
        alignment: 0.4,
      );
    }
  }

  Color _colorForSender(int? senderId) {
    if (senderId == null) return const Color(0xFF00A884);
    return _senderPalette[senderId.abs() % _senderPalette.length];
  }

  String _formatTime(DateTime dt) {
    return DateFormat('hh:mm a').format(dt.toLocal());
  }

  String _formatDateForGroup(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final msgDay = DateTime(local.year, local.month, local.day);

    if (msgDay == today) return 'Today';
    if (msgDay == yesterday) return 'Yesterday';
    if (local.year == now.year) {
      return DateFormat('MMM d').format(local);
    }
    return DateFormat('MMM d, yyyy').format(local);
  }

  Future<void> _handleSendOrSaveEdit() async {
    final text = _textController.text.trim();
    if (text.isEmpty && _replyingTo == null && _editingMessage == null) return;

    final chat = context.read<ChatProvider>();
    if (_editingMessage != null) {
      if (text.isEmpty) return;
      final targetId = _editingMessage!.id;
      setState(() {
        _editingMessage = null;
        _textController.clear();
        _showEmojiPicker = false;
      });
      await chat.editMessage(targetId, text);
      _inputFocusNode.requestFocus();
      return;
    }

    if (text.isEmpty) return;
    final replyId = _replyingTo?.id;
    setState(() {
      _replyingTo = null;
      _textController.clear();
      _showEmojiPicker = false;
    });
    await chat.sendMessage(text, replyToMessageId: replyId);
    _inputFocusNode.requestFocus();
    Future.delayed(const Duration(milliseconds: 80), () => _scrollToBottom());
  }

  Future<void> _handlePickAndUpload({String accept = '*/*'}) async {
    setState(() => _showAttachmentMenu = false);
    final picked = await pickWebFile(accept: accept);
    if (picked == null || !mounted) return;

    final chat = context.read<ChatProvider>();
    final replyId = _replyingTo?.id;
    setState(() => _replyingTo = null);

    final ok = await chat.sendAttachment(
      picked.bytes,
      picked.name,
      picked.mimeType,
      replyToMessageId: replyId,
    );
    if (ok) {
      Future.delayed(const Duration(milliseconds: 120), () => _scrollToBottom());
    } else if (mounted && chat.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(chat.errorMessage!), backgroundColor: Colors.redAccent),
      );
    }
  }

  Future<void> _startVoiceRecording() async {
    final started = await _voiceRecorder.start();
    if (!mounted) return;
    if (!started) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Microphone permission denied or unavailable in browser.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    setState(() {
      _isRecordingVoice = true;
      _recordingSeconds = 0;
    });
    _recordingTimer?.cancel();
    _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _recordingSeconds++);
      }
    });
  }

  Future<void> _stopAndSendVoiceNote() async {
    _recordingTimer?.cancel();
    final recorded = await _voiceRecorder.stopAndCollect();
    if (!mounted) return;
    setState(() {
      _isRecordingVoice = false;
      _recordingSeconds = 0;
    });
    if (recorded == null) return;

    final chat = context.read<ChatProvider>();
    final replyId = _replyingTo?.id;
    setState(() => _replyingTo = null);

    final ok = await chat.sendAttachment(
      recorded.bytes,
      recorded.name,
      recorded.mimeType,
      replyToMessageId: replyId,
    );
    if (ok) {
      Future.delayed(const Duration(milliseconds: 120), () => _scrollToBottom());
    }
  }

  void _cancelVoiceRecording() {
    _recordingTimer?.cancel();
    _voiceRecorder.cancel();
    setState(() {
      _isRecordingVoice = false;
      _recordingSeconds = 0;
    });
  }

  void _handleDownloadAttachment(ChatAttachment att) {
    final chat = context.read<ChatProvider>();
    final url = chat.resolveAttachmentUrl(att.url, download: true);
    downloadWebFile(url, att.name);
    _closeContextMenu();
  }

  void _openContextMenu(ChatMessage message, Offset globalPosition) {
    if (message.isDeleted || message.isSystem) return;
    setState(() {
      _menuMessage = message;
      _menuAnchorOffset = globalPosition;
      _showReactionEmojiPicker = false;
    });
  }

  void _closeContextMenu() {
    if (_menuMessage != null || _showReactionEmojiPicker) {
      setState(() {
        _menuMessage = null;
        _showReactionEmojiPicker = false;
      });
    }
  }

  void _startEditing(ChatMessage message) {
    if (message.senderId != widget.currentUserId || message.isDeleted) return;
    setState(() {
      _editingMessage = message;
      _replyingTo = null;
      _textController.text = message.content;
      _menuMessage = null;
    });
    _inputFocusNode.requestFocus();
  }

  void _cancelReplyOrEdit() {
    setState(() {
      _replyingTo = null;
      _editingMessage = null;
      _textController.clear();
    });
  }

  void _toggleAudioPlay(ChatMessage msg) {
    if (msg.file == null) return;
    final chat = context.read<ChatProvider>();
    if (_playingAudioMessageId == msg.id) {
      _audioController.stop();
      setState(() {
        _playingAudioMessageId = null;
        _audioProgress = 0.0;
      });
      return;
    }

    final url = chat.resolveAttachmentUrl(msg.file!.url);
    setState(() {
      _playingAudioMessageId = msg.id;
      _audioProgress = 0.0;
    });
    _audioController.play(
      url,
      onEnded: () {
        if (mounted) {
          setState(() {
            _playingAudioMessageId = null;
            _audioProgress = 0.0;
          });
        }
      },
      onProgress: (p) {
        if (mounted && _playingAudioMessageId == msg.id) {
          setState(() => _audioProgress = p);
        }
      },
    );
  }

  List<int> _computeSearchMatches(List<ChatMessage> messages) {
    if (_inChatSearchQuery.isEmpty) return [];
    final q = _inChatSearchQuery.toLowerCase();
    final matches = <int>[];
    for (final m in messages) {
      if (m.isDeleted) continue;
      if (m.content.toLowerCase().contains(q) ||
          (m.file?.name.toLowerCase().contains(q) ?? false) ||
          (m.senderName?.toLowerCase().contains(q) ?? false)) {
        matches.add(m.id);
      }
    }
    return matches;
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final messages = chat.activeMessages;
    final isDark = widget.isDark;

    final headerBg = isDark ? const Color(0xFF202C33) : const Color(0xFFF0F2F5);
    final border = isDark ? const Color(0xFF2A3942) : const Color(0xFFE9EDEF);
    final textPrimary = isDark ? const Color(0xFFE9EDEF) : const Color(0xFF111B21);
    final textMuted = isDark ? const Color(0xFFAEBAC1) : const Color(0xFF667781);

    final searchMatches = _computeSearchMatches(messages);

    if (chat.isLoadingMessages) {
      _wasLoadingMessages = true;
      _needsInitialScrollToBottom = true;
      _suppressAnimationsForInitialBatch = true;
    } else {
      if (_wasLoadingMessages) {
        _wasLoadingMessages = false;
        _needsInitialScrollToBottom = true;
        _userHasScrolledUp = false;
      }
      if (messages.isNotEmpty) {
        final lastId = messages.last.id;
        if (_needsInitialScrollToBottom) {
          _needsInitialScrollToBottom = false;
          _userHasScrolledUp = false;
          _lastRenderedMessageCount = messages.length;
          _lastRenderedLastMessageId = lastId;
          _initialScrollSettleDeadline =
              DateTime.now().add(const Duration(milliseconds: 700));
          _performInitialScrollToBottom();
        } else if (messages.length > _lastRenderedMessageCount ||
            lastId != _lastRenderedLastMessageId) {
          _lastRenderedMessageCount = messages.length;
          _lastRenderedLastMessageId = lastId;
          final lastIsOwn = messages.last.senderId == widget.currentUserId;
          if (!_userHasScrolledUp || lastIsOwn) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
          }
        }
      } else {
        _lastRenderedMessageCount = 0;
        _lastRenderedLastMessageId = null;
      }
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        _closeContextMenu();
        if (_showAttachmentMenu) setState(() => _showAttachmentMenu = false);
        if (_showEmojiPicker) setState(() => _showEmojiPicker = false);
      },
      child: Stack(
        children: [
          Column(
            children: [
              // 1. Chat Header (Exact match to ChatBox.txt .chatHeader)
              _buildChatHeader(headerBg, border, textPrimary, textMuted),

              // 1b. In-chat Message Search Bar (when search icon clicked)
              if (_showInChatSearch)
                _buildInChatSearchBar(headerBg, border, textPrimary, textMuted, searchMatches),

              // 2. WebSocket connection indicator if reconnecting
              if (chat.connectionState != SocketConnectionState.connected)
                _buildConnectionBanner(chat.connectionState, isDark),

              // 3. Messages Container with WhatsApp Wallpaper
              Expanded(
                child: CustomPaint(
                  painter: ChatWallpaperPainter(isDark: isDark),
                  child: chat.isLoadingMessages
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFF00A884)))
                      : messages.isEmpty
                          ? _buildEmptyMessages(textMuted)
                          : _buildGroupedMessagesList(messages, searchMatches, isDark, textPrimary, textMuted),
                ),
              ),

              // 4. Reply / Edit Preview Bar (ChatBox.txt .replyPreview)
              if (_replyingTo != null || _editingMessage != null)
                _buildReplyOrEditPreview(isDark, border, textPrimary, textMuted),

              // 5. Message Input Area (or Voice Recording Bar)
              _buildMessageInputBar(isDark, border, textPrimary, textMuted, chat),
            ],
          ),

          // Full-screen transparent backdrop to dismiss popups on ANY outside click (including over other messages)
          if (_menuMessage != null || _showEmojiPicker || _showAttachmentMenu)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  _closeContextMenu();
                  if (_showEmojiPicker || _showAttachmentMenu) {
                    setState(() {
                      _showEmojiPicker = false;
                      _showAttachmentMenu = false;
                    });
                  }
                },
                onSecondaryTapDown: (_) {
                  _closeContextMenu();
                  if (_showEmojiPicker || _showAttachmentMenu) {
                    setState(() {
                      _showEmojiPicker = false;
                      _showAttachmentMenu = false;
                    });
                  }
                },
                child: const SizedBox.expand(),
              ),
            ),

          // Floating Emoji Picker above Input
          if (_showEmojiPicker)
            Positioned(
              bottom: (_replyingTo != null || _editingMessage != null) ? 140 : 76,
              left: widget.isMobile ? 10 : 16,
              right: widget.isMobile ? 10 : null,
              child: GestureDetector(
                onTap: () {}, // Prevent outside-tap dismissal inside picker
                child: ChatEmojiPicker(
                  isDark: isDark,
                  width: widget.isMobile ? MediaQuery.of(context).size.width - 20 : 320,
                  height: 340,
                  onEmojiSelected: (emoji) {
                    final sel = _textController.selection;
                    final text = _textController.text;
                    if (sel.isValid && sel.start >= 0) {
                      final newText = text.replaceRange(sel.start, sel.end, emoji);
                      _textController.value = TextEditingValue(
                        text: newText,
                        selection: TextSelection.collapsed(offset: sel.start + emoji.length),
                      );
                    } else {
                      _textController.text = text + emoji;
                    }
                  },
                ),
              ),
            ),

          // Floating Attachment Dropdown Menu
          if (_showAttachmentMenu)
            Positioned(
              bottom: (_replyingTo != null || _editingMessage != null) ? 140 : 76,
              right: 76,
              child: GestureDetector(
                onTap: () {},
                child: Container(
                  width: 195,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF233138) : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.22),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _attachmentMenuItem(
                        icon: Icons.image_rounded,
                        color: const Color(0xFF8B5CF6),
                        label: 'Photos & Images',
                        isDark: isDark,
                        textPrimary: textPrimary,
                        onTap: () => _handlePickAndUpload(accept: 'image/*'),
                      ),
                      _attachmentMenuItem(
                        icon: Icons.insert_drive_file_rounded,
                        color: const Color(0xFF0284C7),
                        label: 'Document / File',
                        isDark: isDark,
                        textPrimary: textPrimary,
                        onTap: () => _handlePickAndUpload(accept: '*/*'),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Floating Message Context Menu (ChatBox.txt .messageMenu)
          if (_menuMessage != null && _menuAnchorOffset != null)
            _buildFloatingMessageMenu(context, isDark, textPrimary, textMuted),
        ],
      ),
    );
  }

  Widget _attachmentMenuItem({
    required IconData icon,
    required Color color,
    required String label,
    required bool isDark,
    required Color textPrimary,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(color: textPrimary, fontSize: 13.5, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatHeader(Color headerBg, Color border, Color textPrimary, Color textMuted) {
    final c = widget.conversation;
    final title = c.getTitle(widget.currentUserId);
    final subtitle = c.membersSubtitle(widget.currentUserId);
    final anyOnline = c.hasAnyOtherOnline(widget.currentUserId);
    final activeCount = c.activeParticipants.length;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: headerBg,
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Row(
        children: [
          if (widget.onBack != null) ...[
            IconButton(
              icon: const Icon(Icons.arrow_back),
              color: textMuted,
              onPressed: widget.onBack,
              tooltip: 'Back to Chats',
            ),
            const SizedBox(width: 4),
          ],

          // Clickable Group User Area (.chatUser -> opens Group Info Sidebar)
          Expanded(
            child: InkWell(
              onTap: widget.onToggleGroupInfo,
              borderRadius: BorderRadius.circular(10),
              hoverColor: widget.isDark ? const Color(0xFF0F1011) : const Color(0xFFE8DED5),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  children: [
                    Stack(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [Color(0xFF00A884), Color(0xFF008069)],
                            ),
                          ),
                          child: const Icon(Icons.groups_rounded, color: Colors.white, size: 24),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            width: 13,
                            height: 13,
                            decoration: BoxDecoration(
                              color: anyOnline ? const Color(0xFF06AA06) : const Color(0xFFAEBAC1),
                              shape: BoxShape.circle,
                              border: Border.all(color: headerBg, width: 2),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: textPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF00A884).withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'GROUP ($activeCount)',
                                  style: const TextStyle(
                                    color: Color(0xFF00A884),
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: textMuted, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Chat Actions (Search + 3-dots menu from ChatBox.txt)
          IconButton(
            icon: Icon(
              _showInChatSearch ? Icons.search_off : Icons.search,
              color: _showInChatSearch ? const Color(0xFF00A884) : textMuted,
              size: 21,
            ),
            tooltip: 'Search messages',
            onPressed: () {
              setState(() {
                _showInChatSearch = !_showInChatSearch;
                if (!_showInChatSearch) {
                  _inChatSearchQuery = '';
                  _inChatSearchController.clear();
                }
              });
            },
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: textMuted, size: 21),
            color: widget.isDark ? const Color(0xFF233138) : Colors.white,
            onSelected: (val) {
              if (val == 'info') {
                widget.onToggleGroupInfo();
              } else if (val == 'search') {
                setState(() => _showInChatSearch = true);
              } else if (val == 'theme') {
                widget.onToggleTheme();
              } else if (val == 'refresh') {
                context.read<ChatProvider>().selectConversation(widget.conversation);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'info',
                child: Row(
                  children: [
                    Icon(Icons.group_outlined, size: 18, color: textPrimary),
                    const SizedBox(width: 10),
                    Text('Group Info & Members', style: TextStyle(color: textPrimary, fontSize: 13.5)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'search',
                child: Row(
                  children: [
                    Icon(Icons.search, size: 18, color: textPrimary),
                    const SizedBox(width: 10),
                    Text('Search in Chat', style: TextStyle(color: textPrimary, fontSize: 13.5)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'refresh',
                child: Row(
                  children: [
                    Icon(Icons.refresh, size: 18, color: textPrimary),
                    const SizedBox(width: 10),
                    Text('Refresh Messages', style: TextStyle(color: textPrimary, fontSize: 13.5)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'theme',
                child: Row(
                  children: [
                    Icon(widget.isDark ? Icons.wb_sunny_outlined : Icons.nights_stay_outlined,
                        size: 18, color: textPrimary),
                    const SizedBox(width: 10),
                    Text(widget.isDark ? 'Light Mode' : 'Dark Mode',
                        style: TextStyle(color: textPrimary, fontSize: 13.5)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInChatSearchBar(
    Color headerBg,
    Color border,
    Color textPrimary,
    Color textMuted,
    List<int> matches,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: headerBg,
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: widget.isDark ? const Color(0xFF2A3942) : Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: TextField(
                controller: _inChatSearchController,
                autofocus: true,
                onChanged: (v) {
                  setState(() {
                    _inChatSearchQuery = v.trim();
                    _activeSearchMatchIdx = 0;
                  });
                },
                style: TextStyle(color: textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Search messages in this group...',
                  hintStyle: TextStyle(color: textMuted, fontSize: 12.5),
                  prefixIcon: Icon(Icons.search, size: 17, color: textMuted),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                ),
              ),
            ),
          ),
          if (_inChatSearchQuery.isNotEmpty) ...[
            const SizedBox(width: 10),
            Text(
              matches.isEmpty
                  ? '0 results'
                  : '${(_activeSearchMatchIdx % matches.length) + 1} / ${matches.length}',
              style: TextStyle(color: textMuted, fontSize: 12),
            ),
            IconButton(
              icon: Icon(Icons.keyboard_arrow_up, color: textMuted, size: 20),
              onPressed: matches.isEmpty
                  ? null
                  : () {
                      setState(() {
                        _activeSearchMatchIdx = (_activeSearchMatchIdx - 1 + matches.length) % matches.length;
                      });
                      _scrollToMessage(matches[_activeSearchMatchIdx]);
                    },
            ),
            IconButton(
              icon: Icon(Icons.keyboard_arrow_down, color: textMuted, size: 20),
              onPressed: matches.isEmpty
                  ? null
                  : () {
                      setState(() {
                        _activeSearchMatchIdx = (_activeSearchMatchIdx + 1) % matches.length;
                      });
                      _scrollToMessage(matches[_activeSearchMatchIdx]);
                    },
            ),
          ],
          IconButton(
            icon: Icon(Icons.close, color: textMuted, size: 19),
            onPressed: () {
              setState(() {
                _showInChatSearch = false;
                _inChatSearchQuery = '';
                _inChatSearchController.clear();
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildConnectionBanner(SocketConnectionState state, bool isDark) {
    final isConnecting = state == SocketConnectionState.connecting;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
      color: isConnecting
          ? const Color(0xFFF59E0B).withValues(alpha: 0.16)
          : const Color(0xFFEF4444).withValues(alpha: 0.16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isConnecting ? Icons.sync : Icons.wifi_off,
            size: 13,
            color: isConnecting ? const Color(0xFFF59E0B) : const Color(0xFFEF4444),
          ),
          const SizedBox(width: 6),
          Text(
            isConnecting ? 'Connecting live group socket...' : 'Offline mode (REST fallback active)',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: isConnecting ? const Color(0xFFF59E0B) : const Color(0xFFEF4444),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyMessages(Color textMuted) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: widget.isDark ? const Color(0xFF202C33) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
            ),
          ],
        ),
        child: Text(
          'Say hello to your ride group members!',
          style: TextStyle(color: textMuted, fontSize: 13.5, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }

  Widget _buildGroupedMessagesList(
    List<ChatMessage> messages,
    List<int> searchMatches,
    bool isDark,
    Color textPrimary,
    Color textMuted,
  ) {
    // Build flat items list containing DateSeparator + Message entries
    final List<dynamic> items = [];
    String? currentDayKey;
    for (final msg in messages) {
      final local = msg.createdAt.toLocal();
      final dayKey = '${local.year}-${local.month}-${local.day}';
      if (dayKey != currentDayKey) {
        currentDayKey = dayKey;
        items.add(_formatDateForGroup(msg.createdAt));
      }
      items.add(msg);
    }

    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        final deadline = _initialScrollSettleDeadline;
        if (!_userHasScrolledUp &&
            deadline != null &&
            DateTime.now().isBefore(deadline) &&
            notification.metrics.pixels < notification.metrics.maxScrollExtent - 1.0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _userHasScrolledUp) return;
            final d = _initialScrollSettleDeadline;
            if (d != null && DateTime.now().isBefore(d)) {
              _scrollToBottom(jump: true);
            }
          });
        }
        return false;
      },
      child: NotificationListener<UserScrollNotification>(
        onNotification: (notification) {
          if (notification.direction != ScrollDirection.idle) {
            _initialScrollSettleDeadline = null;
          }
          return false;
        },
        child: ListView.builder(
          controller: _scrollController,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          itemCount: items.length,
          itemBuilder: (ctx, idx) {
            final item = items[idx];
            if (item is String) {
              return _buildDateSeparator(item, isDark, textMuted);
            }
            final msg = item as ChatMessage;
            _messageKeys.putIfAbsent(msg.id, () => GlobalKey());

            if (msg.isSystem) {
              return _buildSystemMessage(msg, isDark, textMuted);
            }

            final isFirstRender = !_seenMessageIds.contains(msg.id);
            _seenMessageIds.add(msg.id);

            final isMatch = searchMatches.contains(msg.id);
            final isFocusedMatch = searchMatches.isNotEmpty &&
                searchMatches[_activeSearchMatchIdx % searchMatches.length] == msg.id;

            return _buildMessageBubbleWrapper(
              msg: msg,
              animate: !_suppressAnimationsForInitialBatch && isFirstRender,
              isSearchMatch: isMatch,
              isFocusedSearchMatch: isFocusedMatch,
              isDark: isDark,
              textPrimary: textPrimary,
              textMuted: textMuted,
            );
          },
        ),
      ),
    );
  }

  Widget _buildDateSeparator(String label, bool isDark, Color textMuted) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF202C33) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 2,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Text(
            label,
            style: TextStyle(
              color: textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSystemMessage(ChatMessage msg, bool isDark, Color textMuted) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 460),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF202C33).withValues(alpha: 0.92)
                : const Color(0xFFFFFFFF).withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFF00A884).withValues(alpha: 0.25),
            ),
          ),
          child: Text(
            msg.content,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isDark ? const Color(0xFFAEBAC1) : const Color(0xFF54656F),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMessageBubbleWrapper({
    required ChatMessage msg,
    required bool animate,
    required bool isSearchMatch,
    required bool isFocusedSearchMatch,
    required bool isDark,
    required Color textPrimary,
    required Color textMuted,
  }) {
    final isOwn = msg.senderId == widget.currentUserId;
    final deleted = msg.isDeleted;

    final bubbleColor = deleted
        ? (isDark ? const Color(0xFF2A3942) : Colors.transparent)
        : isOwn
            ? (isDark ? const Color(0xFF005C4B) : const Color(0xFFD9FDD3))
            : (isDark ? const Color(0xFF202C33) : Colors.white);

    final borderRadius = BorderRadius.only(
      topLeft: Radius.circular(!isOwn && !deleted ? 0 : 8),
      topRight: Radius.circular(isOwn && !deleted ? 0 : 8),
      bottomLeft: const Radius.circular(8),
      bottomRight: const Radius.circular(8),
    );

    final groupedReactions = _groupReactions(msg.reactions);
    final isHovered = _hoveredMessageId == msg.id;

    Widget bubbleContent = Container(
      key: _messageKeys[msg.id],
      margin: const EdgeInsets.only(bottom: 8),
      width: double.infinity,
      alignment: isOwn ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: isOwn ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          MouseRegion(
            onEnter: (_) => setState(() => _hoveredMessageId = msg.id),
            onExit: (_) {
              if (_hoveredMessageId == msg.id) {
                setState(() => _hoveredMessageId = null);
              }
            },
            child: GestureDetector(
              onSecondaryTapDown: (details) => _openContextMenu(msg, details.globalPosition),
              onLongPressStart: (details) => _openContextMenu(msg, details.globalPosition),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * (widget.isMobile ? 0.78 : 0.45),
                ),
                child: Stack(
                  alignment: isOwn ? AlignmentDirectional.topEnd : AlignmentDirectional.topStart,
                  children: [
                    Container(
                      padding: deleted
                          ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
                          : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: bubbleColor,
                        borderRadius: borderRadius,
                        border: deleted
                            ? Border.all(color: const Color(0xFF6C757D), width: 2)
                            : isFocusedSearchMatch
                                ? Border.all(color: const Color(0xFFF59E0B), width: 2)
                                : isSearchMatch
                                    ? Border.all(color: const Color(0xFF00A884), width: 1.5)
                                    : null,
                        boxShadow: deleted
                            ? null
                            : [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: isHovered ? 0.2 : 0.07),
                                  blurRadius: isHovered ? 5 : 1.5,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Group Chat Sender Name on received messages
                          if (!isOwn && !deleted)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4, right: 18),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    msg.senderName ?? 'Member',
                                    style: TextStyle(
                                      color: _colorForSender(msg.senderId),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (msg.senderRole == 'PROVIDER') ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF00A884).withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        'Host',
                                        style: TextStyle(
                                          color: Color(0xFF00A884),
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),

                          // Reply Indicator (ChatBox.txt .replyIndicator)
                          if (!deleted && msg.replyTo != null)
                            InkWell(
                              onTap: () => _scrollToMessage(msg.replyTo!.id),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.only(bottom: 5),
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.1)
                                          : Colors.black.withValues(alpha: 0.1),
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 3,
                                      height: 34,
                                      margin: const EdgeInsets.only(right: 8),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF4FC3F7),
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                    Flexible(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            msg.replyTo!.senderName == widget.conversation.participants
                                                    .where((p) => p.userId == widget.currentUserId)
                                                    .map((p) => p.fullName)
                                                    .firstOrNull
                                                ? 'You'
                                                : msg.replyTo!.senderName,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFF4FC3F7),
                                            ),
                                          ),
                                          Text(
                                            msg.replyTo!.text.isNotEmpty
                                                ? (msg.replyTo!.text.length > 50
                                                    ? '${msg.replyTo!.text.substring(0, 50)}...'
                                                    : msg.replyTo!.text)
                                                : 'Attachment',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: isDark
                                                  ? const Color(0xFFAEBAC1)
                                                  : const Color(0xFF757575),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                          // Message Body: Deleted / File / Text
                          if (deleted)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.block,
                                  size: 15,
                                  color: isDark ? const Color(0xFFAEBAC1) : const Color(0xFF6C757D),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    msg.deletedDisplayText(widget.currentUserId),
                                    style: TextStyle(
                                      color: isDark ? const Color(0xFFAEBAC1) : const Color(0xFF6C757D),
                                      fontStyle: FontStyle.italic,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          else ...[
                            if (msg.file != null)
                              _buildAttachmentContent(msg, msg.file!, isDark, textPrimary, textMuted),
                            if (msg.content.isNotEmpty)
                              Padding(
                                padding: EdgeInsets.only(top: msg.file != null ? 6 : 0),
                                child: _buildHighlightedText(msg.content, textPrimary),
                              ),
                          ],

                          // Message Meta: Time + (edited) + Read Receipt (IoCheckmarkDone)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  _formatTime(msg.createdAt),
                                  style: TextStyle(fontSize: 11, color: textMuted),
                                ),
                                if (!deleted && msg.edited) ...[
                                  const SizedBox(width: 5),
                                  Text(
                                    '(edited)',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: isDark ? const Color(0xFFCCCCCC) : const Color(0xFF999999),
                                    ),
                                  ),
                                ],
                                if (!deleted && isOwn) ...[
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.done_all,
                                    size: 15,
                                    color: msg.status == 'read'
                                        ? const Color(0xFF53BDEB)
                                        : textMuted,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Subtle Hover Quick Menu Button (also works with right-click & long-press)
                    if (!deleted && isHovered)
                      Positioned(
                        top: 2,
                        right: 2,
                        child: Builder(
                          builder: (btnCtx) => InkWell(
                            onTap: () {
                              final box = btnCtx.findRenderObject() as RenderBox?;
                              final pos = box != null
                                  ? box.localToGlobal(Offset(box.size.width, box.size.height))
                                  : const Offset(300, 300);
                              _openContextMenu(msg, pos);
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: bubbleColor.withValues(alpha: 0.9),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(Icons.keyboard_arrow_down, size: 17, color: textMuted),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),

          // Reactions Row (ChatBox.txt .reactions)
          if (!deleted && groupedReactions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                alignment: isOwn ? WrapAlignment.end : WrapAlignment.start,
                children: groupedReactions.entries.map((entry) {
                  final emoji = entry.key;
                  final info = entry.value;
                  final bg = info.byMe
                      ? (isDark ? const Color(0xFF005C4B) : const Color(0xFFD9FDD3))
                      : (isDark ? const Color(0xFF233138) : Colors.white);

                  return Tooltip(
                    message: info.users.join(', '),
                    child: InkWell(
                      onTap: () {
                        final chat = context.read<ChatProvider>();
                        if (info.byMe) {
                          chat.removeReaction(msg.id);
                        } else {
                          chat.toggleReaction(msg.id, emoji);
                        }
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 1.5,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Text(
                          info.count > 1 ? '$emoji ${info.count}' : emoji,
                          style: TextStyle(fontSize: 12, color: textPrimary),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );

    if (animate) {
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
        builder: (_, value, child) => Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, (1.0 - value) * 10),
            child: child,
          ),
        ),
        child: bubbleContent,
      );
    }

    return bubbleContent;
  }

  Widget _buildHighlightedText(String text, Color textPrimary) {
    if (_inChatSearchQuery.isEmpty) {
      return SelectableText(
        text,
        contextMenuBuilder: (_, __) => const SizedBox.shrink(),
        style: TextStyle(color: textPrimary, fontSize: 14.5, height: 1.38),
      );
    }

    final lower = text.toLowerCase();
    final q = _inChatSearchQuery.toLowerCase();
    final spans = <TextSpan>[];
    int start = 0;

    while (true) {
      final index = lower.indexOf(q, start);
      if (index < 0) {
        spans.add(TextSpan(text: text.substring(start)));
        break;
      }
      if (index > start) {
        spans.add(TextSpan(text: text.substring(start, index)));
      }
      spans.add(TextSpan(
        text: text.substring(index, index + q.length),
        style: const TextStyle(
          backgroundColor: Color(0xFFFDE047),
          color: Colors.black,
          fontWeight: FontWeight.bold,
        ),
      ));
      start = index + q.length;
    }

    return RichText(
      text: TextSpan(
        style: TextStyle(color: textPrimary, fontSize: 14.5, height: 1.38),
        children: spans,
      ),
    );
  }

  Widget _buildAttachmentContent(
    ChatMessage msg,
    ChatAttachment att,
    bool isDark,
    Color textPrimary,
    Color textMuted,
  ) {
    final chat = context.read<ChatProvider>();
    final viewUrl = chat.resolveAttachmentUrl(att.url);

    if (att.isImage) {
      return InkWell(
        onTap: () => widget.onOpenImageModal(att),
        borderRadius: BorderRadius.circular(6),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280, maxHeight: 240),
            child: Image.network(
              viewUrl,
              fit: BoxFit.cover,
              frameBuilder: (_, child, frame, __) {
                if (frame != null) {
                  _nudgeBottomDuringInitialSettle();
                }
                return child;
              },
              loadingBuilder: (_, child, progress) {
                if (progress == null) return child;
                return const SizedBox(
                  width: 200,
                  height: 140,
                  child: Center(child: CircularProgressIndicator(color: Color(0xFF00A884), strokeWidth: 2)),
                );
              },
              errorBuilder: (_, __, ___) => Container(
                width: 200,
                height: 120,
                color: isDark ? const Color(0xFF2A3942) : const Color(0xFFF0F2F5),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.broken_image_outlined, color: textMuted),
                    const SizedBox(height: 4),
                    Text(att.name, style: TextStyle(color: textMuted, fontSize: 11)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (att.isAudio) {
      final isPlaying = _playingAudioMessageId == msg.id;
      return Container(
        width: 240,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: isDark ? Colors.black.withValues(alpha: 0.2) : Colors.black.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            IconButton(
              icon: Icon(
                isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
                color: const Color(0xFF00A884),
                size: 32,
              ),
              onPressed: () => _toggleAudioPlay(msg),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(
                    value: isPlaying ? _audioProgress : 0.0,
                    backgroundColor: textMuted.withValues(alpha: 0.3),
                    color: const Color(0xFF00A884),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Voice message • ${att.formattedSize}',
                    style: TextStyle(color: textMuted, fontSize: 11),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: Icon(Icons.download, size: 18, color: textMuted),
              onPressed: () => _handleDownloadAttachment(att),
              tooltip: 'Download',
            ),
          ],
        ),
      );
    }

    // Document / Other file (ChatBox.txt .fileMessage)
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isDark ? Colors.black.withValues(alpha: 0.2) : const Color(0xFFF0F2F5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 46,
            height: 48,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF2A3942) : Colors.white,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Text('📄', style: TextStyle(fontSize: 24)),
                Positioned(
                  bottom: 2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      att.extensionLabel,
                      style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () => _handleDownloadAttachment(att),
                  child: Text(
                    att.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: textPrimary,
                      fontWeight: FontWeight.w500,
                      fontSize: 13.5,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  att.formattedSize,
                  style: TextStyle(color: textMuted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: Icon(Icons.download, size: 19, color: textMuted),
            onPressed: () => _handleDownloadAttachment(att),
            tooltip: 'Download',
          ),
        ],
      ),
    );
  }

  Map<String, _GroupedReactionInfo> _groupReactions(List<ChatReaction> reactions) {
    final map = <String, _GroupedReactionInfo>{};
    for (final r in reactions) {
      final existing = map[r.emoji];
      if (existing == null) {
        map[r.emoji] = _GroupedReactionInfo(
          count: 1,
          byMe: r.userId == widget.currentUserId,
          users: [r.userId == widget.currentUserId ? 'You' : r.userName],
        );
      } else {
        existing.count++;
        if (r.userId == widget.currentUserId) existing.byMe = true;
        existing.users.add(r.userId == widget.currentUserId ? 'You' : r.userName);
      }
    }
    return map;
  }

  Widget _buildFloatingMessageMenu(
    BuildContext context,
    bool isDark,
    Color textPrimary,
    Color textMuted,
  ) {
    final msg = _menuMessage!;
    final isOwn = msg.senderId == widget.currentUserId;
    final screenSize = MediaQuery.of(context).size;

    // Smart positioning matching ChatBox.txt lines 403-430
    const menuWidth = 275.0;
    final estimatedHeight = _showReactionEmojiPicker ? 520.0 : 250.0;

    final RenderBox? rootBox = context.findRenderObject() as RenderBox?;
    final localAnchor = rootBox != null
        ? rootBox.globalToLocal(_menuAnchorOffset!)
        : _menuAnchorOffset!;

    double left = localAnchor.dx;
    double top = localAnchor.dy;

    final maxW = rootBox?.size.width ?? screenSize.width;
    final maxH = rootBox?.size.height ?? screenSize.height;

    if (left + menuWidth > maxW - 10) {
      left = (localAnchor.dx - menuWidth - 10).clamp(10.0, maxW - menuWidth - 10);
    }
    if (top + estimatedHeight > maxH - 10) {
      top = (maxH - estimatedHeight - 10).clamp(10.0, maxH - 100);
    }
    if (left < 10) left = 10;
    if (top < 10) top = 10;

    final menuBg = isDark ? const Color(0xFF233138) : Colors.white;
    final pickerBg = isDark ? const Color(0xFF2A3942) : const Color(0xFFF5F6F6);

    return Positioned(
      left: left,
      top: top,
      child: GestureDetector(
        onTap: () {}, // Keep menu open while clicking inside
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: menuWidth,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: menuBg,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.22),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Quick Reaction Picker Row
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                  decoration: BoxDecoration(
                    color: pickerBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      ..._commonReactions.map((emoji) => InkWell(
                            onTap: () {
                              context.read<ChatProvider>().toggleReaction(msg.id, emoji);
                              _closeContextMenu();
                            },
                            borderRadius: BorderRadius.circular(16),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Text(emoji, style: const TextStyle(fontSize: 17)),
                            ),
                          )),
                      InkWell(
                        onTap: () {
                          setState(() => _showReactionEmojiPicker = !_showReactionEmojiPicker);
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(Icons.sentiment_satisfied_alt_outlined, size: 19, color: textMuted),
                        ),
                      ),
                    ],
                  ),
                ),

                if (_showReactionEmojiPicker) ...[
                  const SizedBox(height: 8),
                  ChatEmojiPicker(
                    isDark: isDark,
                    width: menuWidth - 16,
                    height: 270,
                    onEmojiSelected: (emoji) {
                      context.read<ChatProvider>().toggleReaction(msg.id, emoji);
                      _closeContextMenu();
                    },
                  ),
                ],

                const SizedBox(height: 6),

                // Message Actions (Reply, Copy, Edit, Delete for me, Delete for everyone, Download)
                _contextMenuAction(
                  icon: Icons.reply,
                  label: 'Reply',
                  textPrimary: textPrimary,
                  onTap: () {
                    setState(() {
                      _replyingTo = msg;
                      _editingMessage = null;
                    });
                    _closeContextMenu();
                    _inputFocusNode.requestFocus();
                  },
                ),
                if (msg.content.isNotEmpty)
                  _contextMenuAction(
                    icon: Icons.copy_rounded,
                    label: 'Copy text',
                    textPrimary: textPrimary,
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: msg.content));
                      _closeContextMenu();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Message copied'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                if (isOwn && msg.content.isNotEmpty)
                  _contextMenuAction(
                    icon: Icons.edit_outlined,
                    label: 'Edit',
                    textPrimary: textPrimary,
                    onTap: () => _startEditing(msg),
                  ),
                _contextMenuAction(
                  icon: Icons.delete_outline,
                  label: 'Delete for me',
                  textPrimary: textPrimary,
                  onTap: () {
                    context.read<ChatProvider>().deleteForMe(msg.id);
                    _closeContextMenu();
                  },
                ),
                if (isOwn)
                  _contextMenuAction(
                    icon: Icons.delete_forever_outlined,
                    label: 'Delete for everyone',
                    textPrimary: Colors.redAccent,
                    onTap: () {
                      context.read<ChatProvider>().deleteForEveryone(msg.id);
                      _closeContextMenu();
                    },
                  ),
                if (!msg.isDeleted && msg.file != null)
                  _contextMenuAction(
                    icon: Icons.download_rounded,
                    label: 'Download',
                    textPrimary: textPrimary,
                    onTap: () => _handleDownloadAttachment(msg.file!),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _contextMenuAction({
    required IconData icon,
    required String label,
    required Color textPrimary,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 18, color: textPrimary),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(color: textPrimary, fontSize: 13.5, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReplyOrEditPreview(
    bool isDark,
    Color border,
    Color textPrimary,
    Color textMuted,
  ) {
    final bg = isDark ? const Color(0xFF202C33) : const Color(0xFFF0F2F5);
    final innerBg = isDark ? const Color(0xFF2A3942) : Colors.white;

    final isEditing = _editingMessage != null;
    final headerText = isEditing
        ? 'Editing message'
        : 'Replying to ${_replyingTo?.senderId == widget.currentUserId ? "your message" : (_replyingTo?.senderName ?? "Member")}';

    final bodyText = isEditing
        ? _editingMessage!.content
        : (_replyingTo!.content.isNotEmpty
            ? _replyingTo!.content
            : (_replyingTo!.file != null ? 'Attachment: ${_replyingTo!.file!.name}' : ''));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        border: Border(top: BorderSide(color: border)),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: innerBg,
          borderRadius: BorderRadius.circular(8),
          border: const Border(left: BorderSide(color: Color(0xFF4FC3F7), width: 3)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    headerText,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF4FC3F7),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    bodyText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: textPrimary, fontSize: 13),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: Icon(Icons.close, size: 18, color: textMuted),
              onPressed: _cancelReplyOrEdit,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageInputBar(
    bool isDark,
    Color border,
    Color textPrimary,
    Color textMuted,
    ChatProvider chat,
  ) {
    final barBg = isDark ? const Color(0xFF202C33) : const Color(0xFFF0F2F5);
    final inputBg = isDark ? const Color(0xFF2A3942) : Colors.white;
    final hasText = _textController.text.trim().isNotEmpty || _editingMessage != null;

    if (_isRecordingVoice) {
      final mins = (_recordingSeconds ~/ 60).toString().padLeft(2, '0');
      final secs = (_recordingSeconds % 60).toString().padLeft(2, '0');
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        color: barBg,
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
              onPressed: _cancelVoiceRecording,
              tooltip: 'Cancel recording',
            ),
            const SizedBox(width: 8),
            Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Text(
              'Recording voice note... $mins:$secs',
              style: TextStyle(color: textPrimary, fontWeight: FontWeight.w600, fontSize: 14),
            ),
            const Spacer(),
            InkWell(
              onTap: _stopAndSendVoiceNote,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(
                  color: Color(0xFF00A884),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.send, color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: barBg,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Rounded Input Container (Emoji + Multi-line Input + Attachment)
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: inputBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: _inputFocusNode.hasFocus ? const Color(0xFF00A884) : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 38, height: 38),
                    icon: Icon(
                      Icons.sentiment_satisfied_alt_outlined,
                      color: _showEmojiPicker ? const Color(0xFF00A884) : textMuted,
                      size: 22,
                    ),
                    onPressed: () {
                      setState(() {
                        _showEmojiPicker = !_showEmojiPicker;
                        _showAttachmentMenu = false;
                      });
                    },
                    tooltip: 'Emoji',
                  ),
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 120),
                      child: TextField(
                        controller: _textController,
                        focusNode: _inputFocusNode,
                        minLines: 1,
                        maxLines: 5,
                        textAlignVertical: TextAlignVertical.center,
                        style: TextStyle(color: textPrimary, fontSize: 15, height: 1.35),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: _editingMessage != null
                              ? 'Edit message...'
                              : 'Type a message',
                          hintStyle: TextStyle(color: textMuted, fontSize: 14.5),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ),
                  if (chat.isUploading)
                    const SizedBox(
                      width: 38,
                      height: 38,
                      child: Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF00A884)),
                        ),
                      ),
                    )
                  else
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(width: 38, height: 38),
                      icon: Icon(
                        Icons.attach_file,
                        color: _showAttachmentMenu ? const Color(0xFF00A884) : textMuted,
                        size: 21,
                      ),
                      onPressed: () {
                        setState(() {
                          _showAttachmentMenu = !_showAttachmentMenu;
                          _showEmojiPicker = false;
                        });
                      },
                      tooltip: 'Attach image or file',
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Green Circular Send / Mic Button (ChatBox.txt .sendButton)
          InkWell(
            onTap: hasText ? _handleSendOrSaveEdit : _startVoiceRecording,
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: Color(0xFF00A884),
                shape: BoxShape.circle,
              ),
              child: Icon(
                hasText ? Icons.send : Icons.mic,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupedReactionInfo {
  int count;
  bool byMe;
  final List<String> users;

  _GroupedReactionInfo({
    required this.count,
    required this.byMe,
    required this.users,
  });
}
