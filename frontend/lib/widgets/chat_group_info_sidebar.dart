import 'package:flutter/material.dart';
import 'package:ekride_frontend/models/chat_message.dart';
import 'package:ekride_frontend/models/conversation.dart';

class ChatGroupInfoSidebar extends StatefulWidget {
  final ConversationSummary conversation;
  final int currentUserId;
  final List<ChatMessage> messages;
  final bool isDark;
  final VoidCallback onClose;
  final void Function(ChatAttachment attachment) onOpenImage;
  final void Function(ChatAttachment attachment) onDownloadFile;
  final String Function(String url) resolveUrl;

  const ChatGroupInfoSidebar({
    super.key,
    required this.conversation,
    required this.currentUserId,
    required this.messages,
    required this.isDark,
    required this.onClose,
    required this.onOpenImage,
    required this.onDownloadFile,
    required this.resolveUrl,
  });

  @override
  State<ChatGroupInfoSidebar> createState() => _ChatGroupInfoSidebarState();
}

class _ChatGroupInfoSidebarState extends State<ChatGroupInfoSidebar> {
  Participant? _selectedMember;

  @override
  void didUpdateWidget(covariant ChatGroupInfoSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversation.id != widget.conversation.id) {
      _selectedMember = null;
    } else if (_selectedMember != null) {
      final updated = widget.conversation.participants
          .where((p) => p.userId == _selectedMember!.userId)
          .toList();
      if (updated.isNotEmpty) {
        _selectedMember = updated.first;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.isDark ? const Color(0xFF111B21) : Colors.white;
    final headerBg = widget.isDark ? const Color(0xFF202C33) : const Color(0xFFF0F2F5);
    final cardBg = widget.isDark ? const Color(0xFF202C33) : const Color(0xFFF0F2F5);
    final border = widget.isDark ? const Color(0xFF2A3942) : const Color(0xFFE9EDEF);
    final textPrimary = widget.isDark ? const Color(0xFFE9EDEF) : const Color(0xFF111B21);
    final textMuted = widget.isDark ? const Color(0xFFAEBAC1) : const Color(0xFF667781);

    final c = widget.conversation;
    final rideCtx = c.rideContext;
    final activeMembers = c.activeParticipants;
    final anyOnline = c.hasAnyOtherOnline(widget.currentUserId);

    final sharedAttachments = widget.messages
        .where((m) => !m.isDeleted && m.file != null)
        .map((m) => m.file!)
        .toList()
        .reversed
        .toList();

    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: Border(left: BorderSide(color: border)),
      ),
      child: Column(
        children: [
          // Profile / Group Info Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
            decoration: BoxDecoration(
              color: headerBg,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                if (_selectedMember != null)
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    color: textMuted,
                    onPressed: () => setState(() => _selectedMember = null),
                    tooltip: 'Back to Group Info',
                  )
                else
                  const SizedBox(width: 24),
                Expanded(
                  child: Text(
                    _selectedMember != null ? 'Member Profile' : 'Group Info',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textPrimary,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 22),
                  color: textMuted,
                  onPressed: widget.onClose,
                ),
              ],
            ),
          ),

          // Content
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: _selectedMember != null
                  ? _buildMemberProfileView(_selectedMember!, cardBg, textPrimary, textMuted)
                  : _buildGroupOverview(
                      c,
                      rideCtx,
                      activeMembers,
                      anyOnline,
                      sharedAttachments,
                      cardBg,
                      border,
                      textPrimary,
                      textMuted,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMemberProfileView(
    Participant member,
    Color cardBg,
    Color textPrimary,
    Color textMuted,
  ) {
    final initial = member.fullName.isNotEmpty ? member.fullName[0].toUpperCase() : 'U';
    return Column(
      children: [
        // 160px Profile Avatar matching ChatBox.txt profileAvatar
        Stack(
          children: [
            Container(
              width: 160,
              height: 160,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Color(0xFF00A884), Color(0xFF0284C7)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Center(
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 56,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 10,
              right: 10,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: member.online ? const Color(0xFF53BDEB) : const Color(0xFFAEBAC1),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          member.fullName,
          textAlign: TextAlign.center,
          style: TextStyle(color: textPrimary, fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFF00A884).withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            member.role == 'PROVIDER' ? 'Ride Host / Driver' : 'Selected Co-Rider',
            style: const TextStyle(color: Color(0xFF00A884), fontSize: 12, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 20),

        // profileMeta card matching ChatBox.txt
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _metaItem('Email', member.email ?? 'Verified Campus Student', textPrimary, textMuted),
              const SizedBox(height: 14),
              _metaItem('University', member.university ?? 'Campus Network', textPrimary, textMuted),
              if (member.studentId != null && member.studentId!.isNotEmpty) ...[
                const SizedBox(height: 14),
                _metaItem('Student ID', member.studentId!, textPrimary, textMuted),
              ],
              if (member.phone != null && member.phone!.isNotEmpty) ...[
                const SizedBox(height: 14),
                _metaItem('Phone', member.phone!, textPrimary, textMuted),
              ],
              const SizedBox(height: 14),
              _metaItem('Rating', '⭐ ${member.rating.toStringAsFixed(2)} / 5.0', textPrimary, textMuted),
              const SizedBox(height: 14),
              _metaItem(
                'Status',
                member.online ? 'Online' : 'Last seen ${member.lastSeenFormatted}',
                member.online ? const Color(0xFF00A884) : textPrimary,
                textMuted,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGroupOverview(
    ConversationSummary c,
    RideContext? rideCtx,
    List<Participant> activeMembers,
    bool anyOnline,
    List<ChatAttachment> sharedAttachments,
    Color cardBg,
    Color border,
    Color textPrimary,
    Color textMuted,
  ) {
    return Column(
      children: [
        // Group Avatar
        Stack(
          children: [
            Container(
              width: 140,
              height: 140,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Color(0xFF00A884), Color(0xFF008069)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: const Center(
                child: Icon(Icons.groups_rounded, color: Colors.white, size: 64),
              ),
            ),
            Positioned(
              bottom: 8,
              right: 8,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: anyOnline ? const Color(0xFF06AA06) : const Color(0xFFAEBAC1),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          c.getTitle(widget.currentUserId),
          textAlign: TextAlign.center,
          style: TextStyle(color: textPrimary, fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'Ride Group • ${activeMembers.length} Members (2-6 Seats)',
          style: TextStyle(color: textMuted, fontSize: 13.5),
        ),
        const SizedBox(height: 18),

        // Ride Context Metadata Card (.profileMeta)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _metaItem(
                'Route',
                rideCtx != null
                    ? '${rideCtx.originAddress} → ${rideCtx.destinationAddress}'
                    : 'Campus Corridor Ride #${c.rideId}',
                textPrimary,
                textMuted,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _metaItem(
                      'Ride Status',
                      rideCtx?.rideStatus ?? 'CONFIRMED',
                      const Color(0xFF00A884),
                      textMuted,
                    ),
                  ),
                  Expanded(
                    child: _metaItem(
                      'Capacity',
                      '${activeMembers.length} / ${rideCtx?.totalSeats ?? 4} Seats',
                      textPrimary,
                      textMuted,
                    ),
                  ),
                ],
              ),
              if (rideCtx != null && rideCtx.estimatedTotalFare > 0) ...[
                const SizedBox(height: 12),
                _metaItem(
                  'Total Estimated Fare',
                  '৳${rideCtx.estimatedTotalFare.toStringAsFixed(0)}',
                  textPrimary,
                  textMuted,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Selected Group Members List
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Selected Ride Members (${activeMembers.length})',
            style: TextStyle(
              color: textMuted,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: activeMembers.map((member) {
              final isMe = member.userId == widget.currentUserId;
              final initial = member.fullName.isNotEmpty ? member.fullName[0].toUpperCase() : 'U';
              return InkWell(
                onTap: () => setState(() => _selectedMember = member),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      Stack(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: member.role == 'PROVIDER'
                                ? const Color(0xFF00A884)
                                : const Color(0xFF0284C7),
                            child: Text(
                              initial,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                          ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              width: 11,
                              height: 11,
                              decoration: BoxDecoration(
                                color: member.online ? const Color(0xFF06AA06) : const Color(0xFFAEBAC1),
                                shape: BoxShape.circle,
                                border: Border.all(color: cardBg, width: 2),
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
                                    isMe ? '${member.fullName} (You)' : member.fullName,
                                    style: TextStyle(
                                      color: textPrimary,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF00A884).withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    member.role == 'PROVIDER' ? 'Host' : 'Rider',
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
                              '${member.university ?? "Campus"} • ${member.online ? "Online" : "Last seen ${member.lastSeenFormatted}"}',
                              style: TextStyle(color: textMuted, fontSize: 11.5),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, size: 18, color: textMuted),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),

        // Shared Media & Files
        if (sharedAttachments.isNotEmpty) ...[
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Shared Media & Files (${sharedAttachments.length})',
              style: TextStyle(color: textMuted, fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: sharedAttachments.map((att) {
                if (att.isImage) {
                  return InkWell(
                    onTap: () => widget.onOpenImage(att),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        widget.resolveUrl(att.url),
                        width: 72,
                        height: 72,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          width: 72,
                          height: 72,
                          color: border,
                          child: const Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    ),
                  );
                }
                return InkWell(
                  onTap: () => widget.onDownloadFile(att),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: widget.isDark ? const Color(0xFF2A3942) : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(att.isAudio ? Icons.audiotrack : Icons.insert_drive_file,
                            size: 16, color: const Color(0xFF00A884)),
                        const SizedBox(width: 6),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 160),
                          child: Text(
                            att.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: textPrimary, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _metaItem(String label, String value, Color valueColor, Color labelColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: labelColor, fontSize: 12.5, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(color: valueColor, fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ],
    );
  }
}
