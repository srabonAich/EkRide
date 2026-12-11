import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ekride_frontend/models/chat_message.dart';
import 'package:ekride_frontend/models/conversation.dart';
import 'package:ekride_frontend/services/api_service.dart';
import 'package:ekride_frontend/services/chat_provider.dart';
import 'package:ekride_frontend/services/chat_socket_service.dart';
import 'package:ekride_frontend/widgets/chat_group_info_sidebar.dart';
import 'package:ekride_frontend/widgets/chat_room_view.dart';

class _FakeChatApiService extends ApiService {
  List<ChatMessage> messagesToReturn = [];

  @override
  Future<List<ConversationSummary>> getConversations() async => [];

  @override
  Future<List<ChatMessage>> getMessages(int conversationId, {int page = 0, int size = 50}) async {
    return messagesToReturn;
  }

  @override
  Future<void> markAsRead(int conversationId) async {}
}

class _NoopSocketService extends ChatSocketService {
  @override
  void updateToken(String? token) {}

  @override
  void subscribeToConversation(int conversationId) {}
}

ConversationSummary _sampleConversation({String? photoUrl}) {
  return ConversationSummary(
    id: 1,
    rideId: 10,
    title: 'Curzon Hall → Banani',
    status: 'ACTIVE',
    lastMessageAt: DateTime.now(),
    unreadCount: 0,
    participants: [
      Participant(
        userId: 1,
        fullName: 'Abrar Rahman',
        role: 'PROVIDER',
        joinedAt: DateTime.now(),
        active: true,
      ),
      Participant(
        userId: 2,
        fullName: 'Nusrat Jahan',
        university: 'BRAC University',
        profilePhotoUrl: photoUrl,
        role: 'SEEKER',
        joinedAt: DateTime.now(),
        active: true,
      ),
    ],
  );
}

void main() {
  test('Participant.fromJson parses profilePhotoUrl and preserves it in copyWith', () {
    final p = Participant.fromJson({
      'userId': 2,
      'fullName': 'Nusrat Jahan',
      'profilePhotoUrl': '/uploads/avatars/nusrat-1.png',
      'role': 'SEEKER',
      'active': true,
    });

    expect(p.profilePhotoUrl, '/uploads/avatars/nusrat-1.png');
    expect(p.effectivePhotoUrl, '/uploads/avatars/nusrat-1.png');

    final updated = p.copyWith(online: true);
    expect(updated.profilePhotoUrl, '/uploads/avatars/nusrat-1.png');
    expect(updated.online, isTrue);
  });

  testWidgets('ChatGroupInfoSidebar renders resolved profilePhotoUrl and reverts to initials when removed',
      (WidgetTester tester) async {
    final convWithPhoto = _sampleConversation(photoUrl: '/uploads/avatars/nusrat-1.png');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 380,
            child: ChatGroupInfoSidebar(
              conversation: convWithPhoto,
              currentUserId: 1,
              messages: const [],
              isDark: true,
              onClose: () {},
              onOpenImage: (_) {},
              onDownloadFile: (_) {},
              resolveUrl: (u) => u,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final imgs = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(imgs, isNotEmpty);
    final netImg = imgs.first.image as NetworkImage;
    expect(netImg.url, 'http://localhost:8080/uploads/avatars/nusrat-1.png');

    // Open member detail profile and confirm 160px avatar also uses NetworkImage
    await tester.ensureVisible(find.text('Nusrat Jahan'));
    await tester.tap(find.text('Nusrat Jahan'));
    await tester.pump();
    final detailImgs = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(detailImgs, isNotEmpty);
    expect((detailImgs.first.image as NetworkImage).url, 'http://localhost:8080/uploads/avatars/nusrat-1.png');

    // Update conversation removing Nusrat's photo -> reverts to initials cleanly
    final convWithoutPhoto = _sampleConversation(photoUrl: null);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 380,
            child: ChatGroupInfoSidebar(
              conversation: convWithoutPhoto,
              currentUserId: 1,
              messages: const [],
              isDark: true,
              onClose: () {},
              onOpenImage: (_) {},
              onDownloadFile: (_) {},
              resolveUrl: (u) => u,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(Image), findsNothing);
    expect(find.text('N'), findsOneWidget);
  });

  testWidgets('ChatRoomView opens at bottom after initial messages finish loading',
      (WidgetTester tester) async {
    final fakeApi = _FakeChatApiService();
    fakeApi.messagesToReturn = List.generate(
      40,
      (i) => ChatMessage(
        id: i + 1,
        conversationId: 1,
        senderId: (i % 2) + 1,
        senderName: i % 2 == 0 ? 'Abrar Rahman' : 'Nusrat Jahan',
        messageType: 'TEXT',
        content: 'Message #$i — checking scroll to latest message at the bottom of the group chat.',
        createdAt: DateTime.utc(2026, 12, 10, 10, i % 60),
      ),
    );

    final chatProvider = ChatProvider(
      apiService: fakeApi,
      socketService: _NoopSocketService(),
    );
    final conv = _sampleConversation();

    await tester.pumpWidget(
      ChangeNotifierProvider<ChatProvider>.value(
        value: chatProvider,
        child: MaterialApp(
          home: Scaffold(
            body: ChatRoomView(
              conversation: conv,
              currentUserId: 1,
              isDark: true,
              isMobile: false,
              onToggleGroupInfo: () {},
              onToggleTheme: () {},
              onOpenImageModal: (_) {},
            ),
          ),
        ),
      ),
    );

    // Select conversation (triggers loading -> loaded transition)
    await chatProvider.selectConversation(conv);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    // Latest message (#39) must be visible at the bottom, and top message (#0) scrolled past
    expect(
      find.text('Message #39 — checking scroll to latest message at the bottom of the group chat.'),
      findsOneWidget,
    );
    expect(
      find.text('Message #0 — checking scroll to latest message at the bottom of the group chat.'),
      findsNothing,
    );
  });
}
