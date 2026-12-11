import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:ekride_frontend/models/chat_message.dart';
import 'package:ekride_frontend/models/conversation.dart';
import 'package:ekride_frontend/services/app_settings_provider.dart';
import 'package:ekride_frontend/services/auth_provider.dart';
import 'package:ekride_frontend/services/chat_provider.dart';
import 'package:ekride_frontend/services/web_chat_helpers.dart';
import 'package:ekride_frontend/widgets/chat_group_info_sidebar.dart';
import 'package:ekride_frontend/widgets/chat_room_view.dart';
import 'package:ekride_frontend/widgets/conversation_inbox_tile.dart';

class MessengerScreen extends StatefulWidget {
  final int? initialRideId;

  const MessengerScreen({super.key, this.initialRideId});

  @override
  State<MessengerScreen> createState() => _MessengerScreenState();
}

class _MessengerScreenState extends State<MessengerScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  bool _showGroupInfoSidebar = false;
  String _mobileView = 'chats'; // 'chats', 'messages', 'profile'
  ChatAttachment? _modalImage;

  @override
  void initState() {
    super.initState();
    BrowserContextMenu.disableContextMenu();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chat = context.read<ChatProvider>();
      chat.loadConversations();
      if (widget.initialRideId != null) {
        chat.openConversationByRide(widget.initialRideId!);
        _mobileView = 'messages';
      }
    });
  }

  @override
  void dispose() {
    BrowserContextMenu.enableContextMenu();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = context.watch<AppSettingsProvider>();
    final auth = context.watch<AuthProvider>();
    final chat = context.watch<ChatProvider>();

    final isDark = appSettings.isDarkMode;
    final currentUserId = auth.currentUser?.id ?? 0;

    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth <= 768;

    final appBg = isDark ? const Color(0xFF0D1418) : const Color(0xFFF0F2F5);
    final sidebarBg = isDark ? const Color(0xFF111B21) : Colors.white;
    final headerBg = isDark ? const Color(0xFF202C33) : const Color(0xFFF0F2F5);
    final searchBg = isDark ? const Color(0xFF2A3942) : Colors.white;
    final border = isDark ? const Color(0xFF2A3942) : const Color(0xFFE9EDEF);
    final textPrimary = isDark ? const Color(0xFFE9EDEF) : const Color(0xFF111B21);
    final textMuted = isDark ? const Color(0xFFAEBAC1) : const Color(0xFF667781);

    // Sort chat list by lastMessage timestamp descending & filter by searchTerm
    final sortedConversations = [...chat.conversations]
      ..sort((a, b) {
        final ta = a.lastMessage?.createdAt ?? a.lastMessageAt;
        final tb = b.lastMessage?.createdAt ?? b.lastMessageAt;
        return tb.compareTo(ta);
      });

    final filteredConversations = sortedConversations.where((c) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final title = c.getTitle(currentUserId).toLowerCase();
      final lastMsgText = c.lastMessage?.content.toLowerCase() ?? '';
      final memberNames = c.activeParticipants.map((p) => p.fullName.toLowerCase()).join(' ');
      final route = c.rideContext != null
          ? '${c.rideContext!.originAddress} ${c.rideContext!.destinationAddress}'.toLowerCase()
          : '';
      return title.contains(q) || lastMsgText.contains(q) || memberNames.contains(q) || route.contains(q);
    }).toList();

    final activeConv = chat.activeConversation;

    return Scaffold(
      backgroundColor: appBg,
      body: SafeArea(
        child: Stack(
          children: [
            if (isMobile)
              _buildMobileView(
                isDark: isDark,
                currentUserId: currentUserId,
                chat: chat,
                conversations: filteredConversations,
                activeConv: activeConv,
                sidebarBg: sidebarBg,
                headerBg: headerBg,
                searchBg: searchBg,
                border: border,
                textPrimary: textPrimary,
                textMuted: textMuted,
                appSettings: appSettings,
              )
            else
              _buildDesktopThreePane(
                screenWidth: screenWidth,
                isDark: isDark,
                currentUserId: currentUserId,
                chat: chat,
                conversations: filteredConversations,
                activeConv: activeConv,
                sidebarBg: sidebarBg,
                headerBg: headerBg,
                searchBg: searchBg,
                border: border,
                textPrimary: textPrimary,
                textMuted: textMuted,
                appSettings: appSettings,
              ),

            // Full-Screen Image Modal (ChatBox.txt .imageModal)
            if (_modalImage != null)
              _buildImageModal(isDark, chat),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopThreePane({
    required double screenWidth,
    required bool isDark,
    required int currentUserId,
    required ChatProvider chat,
    required List<ConversationSummary> conversations,
    required ConversationSummary? activeConv,
    required Color sidebarBg,
    required Color headerBg,
    required Color searchBg,
    required Color border,
    required Color textPrimary,
    required Color textMuted,
    required AppSettingsProvider appSettings,
  }) {
    final sidebarWidth = (screenWidth * 0.30).clamp(300.0, 400.0);
    final profileWidth = (screenWidth * 0.28).clamp(300.0, 380.0);

    return Row(
      children: [
        // 1. Left Sidebar
        SizedBox(
          width: sidebarWidth,
          child: _buildSidebar(
            isDark: isDark,
            currentUserId: currentUserId,
            chat: chat,
            conversations: conversations,
            sidebarBg: sidebarBg,
            headerBg: headerBg,
            searchBg: searchBg,
            border: border,
            textPrimary: textPrimary,
            textMuted: textMuted,
            appSettings: appSettings,
            isMobile: false,
          ),
        ),

        // 2. Middle Chat Area
        Expanded(
          child: activeConv != null
              ? ChatRoomView(
                  conversation: activeConv,
                  currentUserId: currentUserId,
                  isDark: isDark,
                  isMobile: false,
                  onBack: null,
                  onToggleGroupInfo: () {
                    final opening = !_showGroupInfoSidebar;
                    setState(() => _showGroupInfoSidebar = opening);
                    if (opening) {
                      chat.loadConversations(silent: true);
                    }
                  },
                  onToggleTheme: () => appSettings.toggleTheme(),
                  onOpenImageModal: (att) => setState(() => _modalImage = att),
                )
              : _buildNoChatSelected(isDark),
        ),

        // 3. Right Group Info Sidebar (Profile Sidebar)
        if (_showGroupInfoSidebar && activeConv != null)
          SizedBox(
            width: profileWidth,
            child: ChatGroupInfoSidebar(
              conversation: activeConv,
              currentUserId: currentUserId,
              messages: chat.activeMessages,
              isDark: isDark,
              onClose: () => setState(() => _showGroupInfoSidebar = false),
              onOpenImage: (att) => setState(() => _modalImage = att),
              onDownloadFile: (att) {
                final url = chat.resolveAttachmentUrl(att.url, download: true);
                downloadWebFile(url, att.name);
              },
              resolveUrl: (u) => chat.resolveAttachmentUrl(u),
            ),
          ),
      ],
    );
  }

  Widget _buildMobileView({
    required bool isDark,
    required int currentUserId,
    required ChatProvider chat,
    required List<ConversationSummary> conversations,
    required ConversationSummary? activeConv,
    required Color sidebarBg,
    required Color headerBg,
    required Color searchBg,
    required Color border,
    required Color textPrimary,
    required Color textMuted,
    required AppSettingsProvider appSettings,
  }) {
    if (_mobileView == 'profile' && activeConv != null) {
      return ChatGroupInfoSidebar(
        conversation: activeConv,
        currentUserId: currentUserId,
        messages: chat.activeMessages,
        isDark: isDark,
        onClose: () => setState(() => _mobileView = 'messages'),
        onOpenImage: (att) => setState(() => _modalImage = att),
        onDownloadFile: (att) {
          final url = chat.resolveAttachmentUrl(att.url, download: true);
          downloadWebFile(url, att.name);
        },
        resolveUrl: (u) => chat.resolveAttachmentUrl(u),
      );
    }

    if (_mobileView == 'messages' && activeConv != null) {
      return ChatRoomView(
        conversation: activeConv,
        currentUserId: currentUserId,
        isDark: isDark,
        isMobile: true,
        onBack: () {
          chat.clearActiveConversation();
          setState(() => _mobileView = 'chats');
        },
        onToggleGroupInfo: () {
          setState(() => _mobileView = 'profile');
          chat.loadConversations(silent: true);
        },
        onToggleTheme: () => appSettings.toggleTheme(),
        onOpenImageModal: (att) => setState(() => _modalImage = att),
      );
    }

    return _buildSidebar(
      isDark: isDark,
      currentUserId: currentUserId,
      chat: chat,
      conversations: conversations,
      sidebarBg: sidebarBg,
      headerBg: headerBg,
      searchBg: searchBg,
      border: border,
      textPrimary: textPrimary,
      textMuted: textMuted,
      appSettings: appSettings,
      isMobile: true,
    );
  }

  Widget _buildSidebar({
    required bool isDark,
    required int currentUserId,
    required ChatProvider chat,
    required List<ConversationSummary> conversations,
    required Color sidebarBg,
    required Color headerBg,
    required Color searchBg,
    required Color border,
    required Color textPrimary,
    required Color textMuted,
    required AppSettingsProvider appSettings,
    required bool isMobile,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: sidebarBg,
        border: Border(right: BorderSide(color: border)),
      ),
      child: Column(
        children: [
          // Sidebar Header (Back to EkRide + Search Box + Dark/Light Toggle matching ChatBox.txt)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            color: headerBg,
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back),
                  color: textMuted,
                  tooltip: 'Back to EkRide Map',
                  onPressed: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: searchBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.search, size: 18, color: textMuted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: (val) => setState(() => _searchQuery = val.trim()),
                            style: TextStyle(color: textPrimary, fontSize: 14),
                            decoration: InputDecoration(
                              hintText: 'Search ride group chats',
                              hintStyle: TextStyle(color: textMuted, fontSize: 13.5),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(vertical: 8),
                            ),
                          ),
                        ),
                        if (_searchQuery.isNotEmpty)
                          InkWell(
                            onTap: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(Icons.close, size: 17, color: textMuted),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  icon: Icon(
                    isDark ? Icons.wb_sunny_outlined : Icons.nights_stay_outlined,
                    color: textMuted,
                    size: 20,
                  ),
                  tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
                  onPressed: () => appSettings.toggleTheme(),
                ),
              ],
            ),
          ),

          // Chats List
          Expanded(
            child: chat.isLoadingConversations && conversations.isEmpty
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF00A884)))
                : conversations.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.groups_outlined, size: 46, color: textMuted),
                              const SizedBox(height: 12),
                              Text(
                                _searchQuery.isNotEmpty
                                    ? 'No matching ride groups found'
                                    : 'No ride group chats yet',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: textPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Select passengers on the ride planner and confirm a booking to start a group chat with your selected co-riders.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: textMuted, fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: conversations.length,
                        itemBuilder: (ctx, idx) {
                          final c = conversations[idx];
                          final isSelected = chat.activeConversation?.id == c.id;
                          return ConversationInboxTile(
                            conversation: c,
                            currentUserId: currentUserId,
                            isSelected: isSelected,
                            isDark: isDark,
                            onTap: () {
                              chat.selectConversation(c);
                              if (isMobile) {
                                setState(() => _mobileView = 'messages');
                              }
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoChatSelected(bool isDark) {
    return Container(
      color: isDark ? const Color(0xFF111B21) : const Color(0xFFF0F2F5),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: const Color(0xFF00A884).withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.groups_rounded, size: 54, color: Color(0xFF00A884)),
              ),
              const SizedBox(height: 20),
              Text(
                'Welcome to Chatbox',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w600,
                  color: isDark ? const Color(0xFFE9EDEF) : const Color(0xFF41525D),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Select a ride group chat (2-6 riders) to start messaging',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isDark ? const Color(0xFFAEBAC1) : const Color(0xFF667781),
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageModal(bool isDark, ChatProvider chat) {
    final att = _modalImage!;
    final viewUrl = chat.resolveAttachmentUrl(att.url);
    final dlUrl = chat.resolveAttachmentUrl(att.url, download: true);

    return Positioned.fill(
      child: GestureDetector(
        onTap: () => setState(() => _modalImage = null),
        child: Container(
          color: Colors.black.withValues(alpha: 0.85),
          child: Stack(
            children: [
              Center(
                child: GestureDetector(
                  onTap: () {}, // Prevent closing when clicking image
                  child: InteractiveViewer(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.9,
                        maxHeight: MediaQuery.of(context).size.height * 0.9,
                      ),
                      child: Image.network(viewUrl, fit: BoxFit.contain),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 20,
                right: 20,
                child: InkWell(
                  onTap: () => setState(() => _modalImage = null),
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.black.withValues(alpha: 0.8)
                          : Colors.white.withValues(alpha: 0.85),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.close,
                      size: 22,
                      color: isDark ? Colors.white : Colors.black,
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 20,
                right: 20,
                child: InkWell(
                  onTap: () => downloadWebFile(dlUrl, att.name),
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.black.withValues(alpha: 0.8)
                          : Colors.white.withValues(alpha: 0.85),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.download_rounded,
                      size: 22,
                      color: isDark ? Colors.white : Colors.black,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
