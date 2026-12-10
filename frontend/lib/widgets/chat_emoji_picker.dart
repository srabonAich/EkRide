import 'package:flutter/material.dart';

class ChatEmojiPicker extends StatefulWidget {
  final bool isDark;
  final ValueChanged<String> onEmojiSelected;
  final double width;
  final double height;

  const ChatEmojiPicker({
    super.key,
    required this.isDark,
    required this.onEmojiSelected,
    this.width = 300,
    this.height = 350,
  });

  @override
  State<ChatEmojiPicker> createState() => _ChatEmojiPickerState();
}

class _ChatEmojiPickerState extends State<ChatEmojiPicker> {
  final TextEditingController _searchController = TextEditingController();
  int _selectedCategory = 0;
  String _query = '';

  static const List<_EmojiCategory> _categories = [
    _EmojiCategory(
      icon: '😀',
      label: 'Smileys',
      items: [
        _EmojiEntry('😀', 'grin happy smile'),
        _EmojiEntry('😃', 'smile happy joy'),
        _EmojiEntry('😄', 'laugh happy grin'),
        _EmojiEntry('😁', 'grin beam teeth'),
        _EmojiEntry('😆', 'laugh haha xd'),
        _EmojiEntry('😅', 'sweat nervous laugh'),
        _EmojiEntry('🤣', 'rofl laugh crying'),
        _EmojiEntry('😂', 'joy tears laugh lol'),
        _EmojiEntry('🙂', 'smile slight'),
        _EmojiEntry('😉', 'wink flirt'),
        _EmojiEntry('😊', 'blush happy smile'),
        _EmojiEntry('😇', 'angel halo innocent'),
        _EmojiEntry('🥰', 'love hearts adore'),
        _EmojiEntry('😍', 'heart eyes love'),
        _EmojiEntry('🤩', 'star struck excited'),
        _EmojiEntry('😘', 'kiss love'),
        _EmojiEntry('😋', 'yum delicious'),
        _EmojiEntry('😛', 'tongue playful'),
        _EmojiEntry('😜', 'wink tongue crazy'),
        _EmojiEntry('🤪', 'zany silly'),
        _EmojiEntry('🤔', 'think hmm wonder'),
        _EmojiEntry('🤫', 'shh quiet secret'),
        _EmojiEntry('🤭', 'oops giggle'),
        _EmojiEntry('😐', 'neutral meh'),
        _EmojiEntry('😑', 'expressionless'),
        _EmojiEntry('😶', 'no mouth silent'),
        _EmojiEntry('🙄', 'eyeroll whatever'),
        _EmojiEntry('😏', 'smirk'),
        _EmojiEntry('😴', 'sleep tired zzz'),
        _EmojiEntry('😌', 'relieved calm'),
        _EmojiEntry('😔', 'sad pensive'),
        _EmojiEntry('😪', 'sleepy'),
        _EmojiEntry('😷', 'mask sick'),
        _EmojiEntry('🤒', 'fever sick'),
        _EmojiEntry('😎', 'cool sunglasses'),
        _EmojiEntry('🤓', 'nerd glasses'),
        _EmojiEntry('🧐', 'monocle inspect'),
        _EmojiEntry('😕', 'confused'),
        _EmojiEntry('😟', 'worried'),
        _EmojiEntry('😮', 'wow surprised'),
        _EmojiEntry('😯', 'hushed surprised'),
        _EmojiEntry('😲', 'astonished shocked'),
        _EmojiEntry('😳', 'flushed embarrassed'),
        _EmojiEntry('🥺', 'pleading puppy eyes'),
        _EmojiEntry('😢', 'cry sad tear'),
        _EmojiEntry('😭', 'sob crying sad'),
        _EmojiEntry('😤', 'huff angry'),
        _EmojiEntry('😠', 'angry mad'),
        _EmojiEntry('😡', 'rage furious'),
        _EmojiEntry('🤯', 'mind blown'),
        _EmojiEntry('🥳', 'party celebrate'),
      ],
    ),
    _EmojiCategory(
      icon: '👍',
      label: 'Gestures',
      items: [
        _EmojiEntry('👍', 'thumbs up ok yes like'),
        _EmojiEntry('👎', 'thumbs down no dislike'),
        _EmojiEntry('👌', 'ok perfect'),
        _EmojiEntry('✌️', 'peace victory'),
        _EmojiEntry('🤞', 'fingers crossed luck'),
        _EmojiEntry('🤟', 'love you hand'),
        _EmojiEntry('🤘', 'rock'),
        _EmojiEntry('🤙', 'call me shaka'),
        _EmojiEntry('👋', 'wave hi bye hello'),
        _EmojiEntry('🤚', 'raised hand stop'),
        _EmojiEntry('🖐️', 'hand five'),
        _EmojiEntry('👏', 'clap applause bravo'),
        _EmojiEntry('🙌', 'celebrate hooray hands'),
        _EmojiEntry('🤝', 'handshake deal agree'),
        _EmojiEntry('🙏', 'pray please thanks namaste'),
        _EmojiEntry('💪', 'strong muscle flex'),
        _EmojiEntry('☝️', 'point up one'),
        _EmojiEntry('👉', 'point right'),
        _EmojiEntry('👈', 'point left'),
        _EmojiEntry('👇', 'point down'),
        _EmojiEntry('✍️', 'write'),
        _EmojiEntry('🫡', 'salute yes sir'),
        _EmojiEntry('🫶', 'heart hands love'),
      ],
    ),
    _EmojiCategory(
      icon: '❤️',
      label: 'Hearts',
      items: [
        _EmojiEntry('❤️', 'red heart love'),
        _EmojiEntry('🧡', 'orange heart'),
        _EmojiEntry('💛', 'yellow heart'),
        _EmojiEntry('💚', 'green heart'),
        _EmojiEntry('💙', 'blue heart'),
        _EmojiEntry('💜', 'purple heart'),
        _EmojiEntry('🖤', 'black heart'),
        _EmojiEntry('🤍', 'white heart'),
        _EmojiEntry('💔', 'broken heart'),
        _EmojiEntry('💖', 'sparkling heart'),
        _EmojiEntry('💗', 'growing heart'),
        _EmojiEntry('💓', 'beating heart'),
        _EmojiEntry('💞', 'revolving hearts'),
        _EmojiEntry('💕', 'two hearts'),
        _EmojiEntry('🔥', 'fire lit hot'),
        _EmojiEntry('✨', 'sparkles shine'),
        _EmojiEntry('⭐', 'star'),
        _EmojiEntry('🌟', 'glowing star'),
        _EmojiEntry('💯', '100 hundred perfect'),
        _EmojiEntry('🎉', 'party popper congrats'),
        _EmojiEntry('🎊', 'confetti'),
      ],
    ),
    _EmojiCategory(
      icon: '🚗',
      label: 'Rides',
      items: [
        _EmojiEntry('🚗', 'car ride auto'),
        _EmojiEntry('🚕', 'taxi cab'),
        _EmojiEntry('🚙', 'suv carpool'),
        _EmojiEntry('🛺', 'rickshaw cng auto'),
        _EmojiEntry('🏍️', 'bike motorcycle'),
        _EmojiEntry('🚲', 'bicycle'),
        _EmojiEntry('🚌', 'bus'),
        _EmojiEntry('📍', 'pin location here'),
        _EmojiEntry('🗺️', 'map route'),
        _EmojiEntry('🚦', 'traffic light'),
        _EmojiEntry('⛽', 'fuel gas'),
        _EmojiEntry('🛣️', 'highway road'),
        _EmojiEntry('🏫', 'university campus school'),
        _EmojiEntry('🏛️', 'campus building'),
        _EmojiEntry('🏠', 'home house'),
        _EmojiEntry('⏰', 'alarm time clock'),
        _EmojiEntry('⌚', 'watch time'),
        _EmojiEntry('💸', 'money fare cash'),
        _EmojiEntry('💰', 'money bag'),
        _EmojiEntry('📱', 'phone call mobile'),
      ],
    ),
    _EmojiCategory(
      icon: '✅',
      label: 'Symbols',
      items: [
        _EmojiEntry('✅', 'check done yes ok'),
        _EmojiEntry('❌', 'cross no cancel'),
        _EmojiEntry('⚠️', 'warning alert'),
        _EmojiEntry('❓', 'question what'),
        _EmojiEntry('❗', 'exclamation important'),
        _EmojiEntry('💬', 'chat speech bubble'),
        _EmojiEntry('🔔', 'bell notify'),
        _EmojiEntry('📌', 'pin'),
        _EmojiEntry('📎', 'paperclip attach'),
        _EmojiEntry('📄', 'document file'),
        _EmojiEntry('📸', 'camera photo'),
        _EmojiEntry('🎵', 'music note'),
        _EmojiEntry('☀️', 'sun morning'),
        _EmojiEntry('🌙', 'moon night'),
        _EmojiEntry('🌧️', 'rain weather'),
      ],
    ),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.isDark ? const Color(0xFF233138) : Colors.white;
    final inputBg = widget.isDark ? const Color(0xFF2A3942) : const Color(0xFFF0F2F5);
    final border = widget.isDark ? const Color(0xFF2A3942) : const Color(0xFFE9EDEF);
    final textPrimary = widget.isDark ? const Color(0xFFE9EDEF) : const Color(0xFF111B21);
    final textMuted = widget.isDark ? const Color(0xFFAEBAC1) : const Color(0xFF667781);

    final List<_EmojiEntry> visibleEmojis;
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      visibleEmojis = _categories
          .expand((c) => c.items)
          .where((e) => e.keywords.contains(q) || e.emoji.contains(q))
          .toList();
    } else {
      visibleEmojis = _categories[_selectedCategory].items;
    }

    return Material(
      color: Colors.transparent,
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: widget.isDark ? 0.45 : 0.18),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            // Search input
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
              child: Container(
                height: 36,
                decoration: BoxDecoration(
                  color: inputBg,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _query = v.trim()),
                  style: TextStyle(color: textPrimary, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Search emoji...',
                    hintStyle: TextStyle(color: textMuted, fontSize: 12.5),
                    prefixIcon: Icon(Icons.search, size: 17, color: textMuted),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: Icon(Icons.close, size: 15, color: textMuted),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
            ),

            // Category Tabs
            if (_query.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: border)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: List.generate(_categories.length, (i) {
                    final active = i == _selectedCategory;
                    return InkWell(
                      onTap: () => setState(() => _selectedCategory = i),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: active
                              ? const Color(0xFF00A884).withValues(alpha: 0.18)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: active
                              ? const Border(
                                  bottom: BorderSide(color: Color(0xFF00A884), width: 2),
                                )
                              : null,
                        ),
                        child: Tooltip(
                          message: _categories[i].label,
                          child: Text(
                            _categories[i].icon,
                            style: const TextStyle(fontSize: 17),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),

            // Category Label
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _query.isNotEmpty
                      ? 'Search Results (${visibleEmojis.length})'
                      : _categories[_selectedCategory].label,
                  style: TextStyle(
                    color: textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),

            // Emoji Grid
            Expanded(
              child: visibleEmojis.isEmpty
                  ? Center(
                      child: Text(
                        'No emojis found',
                        style: TextStyle(color: textMuted, fontSize: 12.5),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(8),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 7,
                        mainAxisSpacing: 4,
                        crossAxisSpacing: 4,
                      ),
                      itemCount: visibleEmojis.length,
                      itemBuilder: (ctx, idx) {
                        final entry = visibleEmojis[idx];
                        return InkWell(
                          onTap: () => widget.onEmojiSelected(entry.emoji),
                          borderRadius: BorderRadius.circular(8),
                          child: Center(
                            child: Text(
                              entry.emoji,
                              style: const TextStyle(fontSize: 22),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmojiCategory {
  final String icon;
  final String label;
  final List<_EmojiEntry> items;

  const _EmojiCategory({
    required this.icon,
    required this.label,
    required this.items,
  });
}

class _EmojiEntry {
  final String emoji;
  final String keywords;

  const _EmojiEntry(this.emoji, this.keywords);
}
