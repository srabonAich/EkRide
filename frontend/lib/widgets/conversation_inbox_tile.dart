import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:ekride_frontend/models/conversation.dart';

class ConversationInboxTile extends StatefulWidget {
  final ConversationSummary conversation;
  final int currentUserId;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const ConversationInboxTile({
    super.key,
    required this.conversation,
    required this.currentUserId,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<ConversationInboxTile> createState() => _ConversationInboxTileState();
}

class _ConversationInboxTileState extends State<ConversationInboxTile> {
  bool _hovered = false;

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    return DateFormat('hh:mm a').format(local);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.conversation;
    final title = c.getTitle(widget.currentUserId);
    final lastMsg = c.lastMessage;
    final unreadCount = c.unreadCount;
    final isAnyOnline = c.hasAnyOtherOnline(widget.currentUserId);
    final activeCount = c.activeParticipants.length;

    final bgColor = widget.isSelected
        ? (widget.isDark ? const Color(0xFF2A3942) : const Color(0xFFE9EDEF))
        : _hovered
            ? (widget.isDark ? const Color(0xFF2A3942).withValues(alpha: 0.65) : const Color(0xFFF5F6F6))
            : Colors.transparent;

    final borderColor = widget.isDark ? const Color(0xFF2A3942) : const Color(0xFFE9EDEF);
    final textPrimary = widget.isDark ? const Color(0xFFE9EDEF) : const Color(0xFF111B21);
    final textSecondary = widget.isDark ? const Color(0xFFAEBAC1) : const Color(0xFF667781);

    String previewText = 'No messages yet';
    bool showReadReceipt = false;
    bool isRead = false;

    if (lastMsg != null) {
      final isOwn = lastMsg.senderId == widget.currentUserId;
      if (lastMsg.isDeleted) {
        previewText = lastMsg.deletedDisplayText(widget.currentUserId);
      } else if (lastMsg.isSystem) {
        previewText = lastMsg.content;
      } else if (lastMsg.file != null) {
        final nameShort = lastMsg.file!.name.length > 20
            ? '${lastMsg.file!.name.substring(0, 20)}...'
            : lastMsg.file!.name;
        final prefix = isOwn ? 'You: ' : '${(lastMsg.senderName ?? 'Member').split(' ').first}: ';
        previewText = '${prefix}Attachment: $nameShort';
        if (isOwn) {
          showReadReceipt = true;
          isRead = lastMsg.status == 'read';
        }
      } else {
        final body = lastMsg.content.replaceAll('\n', ' ');
        final truncated = body.length > 32 ? '${body.substring(0, 32)}...' : body;
        if (isOwn) {
          previewText = 'You: $truncated';
          showReadReceipt = true;
          isRead = lastMsg.status == 'read';
        } else {
          final senderFirst = (lastMsg.senderName ?? 'Member').split(' ').first;
          previewText = '$senderFirst: $truncated';
        }
      }
    }

    final vehicleType = c.rideContext?.vehicleType ?? 'CAR';
    final avatarIcon = vehicleType == 'BIKE'
        ? Icons.two_wheeler_rounded
        : vehicleType == 'CNG'
            ? Icons.electric_rickshaw_rounded
            : Icons.groups_rounded;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: bgColor,
        child: InkWell(
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: borderColor, width: 1)),
            ),
            child: Row(
              children: [
                // Avatar Container with Online Dot (matching ChatBox.txt)
                Stack(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [Color(0xFF00A884), Color(0xFF008069)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF00A884).withValues(alpha: 0.25),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Icon(avatarIcon, color: Colors.white, size: 26),
                          Positioned(
                            top: 4,
                            left: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '$activeCount',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        width: 15,
                        height: 15,
                        decoration: BoxDecoration(
                          color: isAnyOnline ? const Color(0xFF06AA06) : const Color(0xFFAEBAC1),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: widget.isDark ? const Color(0xFF111B21) : Colors.white,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),

                // Chat Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Chat Header (Title + Time)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            lastMsg != null
                                ? _formatTime(lastMsg.createdAt)
                                : _formatTime(c.lastMessageAt),
                            style: TextStyle(
                              color: unreadCount > 0 ? const Color(0xFF00A884) : textSecondary,
                              fontSize: 11.5,
                              fontWeight: unreadCount > 0 ? FontWeight.w600 : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),

                      // Chat Preview (Text + Checkmark + Unread Badge)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              previewText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: textSecondary,
                                fontSize: 13.5,
                                fontStyle: (lastMsg?.isDeleted ?? false) ? FontStyle.italic : FontStyle.normal,
                              ),
                            ),
                          ),
                          if (showReadReceipt) ...[
                            const SizedBox(width: 5),
                            Icon(
                              Icons.done_all,
                              size: 16,
                              color: isRead ? const Color(0xFF53BDEB) : textSecondary,
                            ),
                          ],
                          if (unreadCount > 0) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              constraints: const BoxConstraints(minWidth: 22),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0CA70D),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '$unreadCount',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
