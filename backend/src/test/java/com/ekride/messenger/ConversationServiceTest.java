package com.ekride.messenger;

import com.ekride.messenger.dto.ChatSocketEventDto;
import com.ekride.messenger.dto.MessageDto;
import com.ekride.messenger.dto.SendMessageRequest;
import com.ekride.messenger.model.*;
import com.ekride.messenger.repository.*;
import com.ekride.messenger.service.ConversationService;
import com.ekride.rides.Ride;
import com.ekride.rides.RideRepository;
import com.ekride.users.User;
import com.ekride.users.UserRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.mockito.Mockito;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.security.access.AccessDeniedException;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

class ConversationServiceTest {

    private ConversationRepository conversationRepo;
    private ConversationParticipantRepository participantRepo;
    private MessageRepository messageRepo;
    private MessageAttachmentRepository attachmentRepo;
    private MessageReactionRepository reactionRepo;
    private MessageHiddenForRepository hiddenForRepo;
    private RideRepository rideRepo;
    private UserRepository userRepo;
    private SimpMessagingTemplate messagingTemplate;
    private ConversationService conversationService;

    @BeforeEach
    void setUp() {
        conversationRepo = Mockito.mock(ConversationRepository.class);
        participantRepo = Mockito.mock(ConversationParticipantRepository.class);
        messageRepo = Mockito.mock(MessageRepository.class);
        attachmentRepo = Mockito.mock(MessageAttachmentRepository.class);
        reactionRepo = Mockito.mock(MessageReactionRepository.class);
        hiddenForRepo = Mockito.mock(MessageHiddenForRepository.class);
        rideRepo = Mockito.mock(RideRepository.class);
        userRepo = Mockito.mock(UserRepository.class);
        messagingTemplate = Mockito.mock(SimpMessagingTemplate.class);

        conversationService = new ConversationService(
                conversationRepo,
                participantRepo,
                messageRepo,
                attachmentRepo,
                reactionRepo,
                hiddenForRepo,
                rideRepo,
                userRepo,
                messagingTemplate
        );
    }

    @Test
    @DisplayName("Every ride (2 to 6 seats) always creates a GROUP conversation")
    void testAllRidesCreateGroupConversation() {
        Ride twoSeatRide = new Ride();
        twoSeatRide.setId(101L);
        twoSeatRide.setCreatorId(1L);
        twoSeatRide.setOriginAddress("TSC");
        twoSeatRide.setDestinationAddress("Banani");
        twoSeatRide.setTotalSeats(2);

        when(conversationRepo.findByRideId(101L)).thenReturn(Optional.empty());
        when(conversationRepo.save(any(Conversation.class))).thenAnswer(i -> {
            Conversation c = i.getArgument(0);
            c.setId(1L);
            return c;
        });

        Conversation conv = conversationService.createConversationForRide(twoSeatRide);
        assertNotNull(conv);
        assertEquals(ConversationType.GROUP, conv.getType(), "All rides must use GROUP chat");
    }

    @Test
    @DisplayName("Group chat adds ONLY creator and selected ride peers")
    void testCreateGroupConversationWithOnlySelectedParticipants() {
        Ride poolRide = new Ride();
        poolRide.setId(300L);
        poolRide.setCreatorId(6L);
        poolRide.setOriginAddress("TSC, DU");
        poolRide.setDestinationAddress("Banani 11");
        poolRide.setTotalSeats(6);

        User creator = new User();
        creator.setId(6L);
        creator.setFullName("Rafiul Hasan");

        User peer2 = new User();
        peer2.setId(2L);
        peer2.setFullName("Nusrat Jahan");

        User peer3 = new User();
        peer3.setId(3L);
        peer3.setFullName("Tanvir Hasan");

        when(conversationRepo.findByRideId(300L)).thenReturn(Optional.empty());
        when(conversationRepo.save(any(Conversation.class))).thenAnswer(i -> {
            Conversation c = i.getArgument(0);
            c.setId(12L);
            return c;
        });
        when(participantRepo.findByConversationIdAndUserId(eq(12L), anyLong())).thenReturn(Optional.empty());
        when(userRepo.findById(6L)).thenReturn(Optional.of(creator));
        when(userRepo.findById(2L)).thenReturn(Optional.of(peer2));
        when(userRepo.findById(3L)).thenReturn(Optional.of(peer3));
        when(messageRepo.save(any(Message.class))).thenAnswer(i -> {
            Message m = i.getArgument(0);
            m.setId(1L);
            return m;
        });

        Conversation conv = conversationService.createGroupConversationWithSelectedParticipants(
                poolRide, 6L, List.of(2L, 3L), null);

        assertEquals(ConversationType.GROUP, conv.getType());

        ArgumentCaptor<ConversationParticipant> partCaptor = ArgumentCaptor.forClass(ConversationParticipant.class);
        verify(participantRepo, times(3)).save(partCaptor.capture());

        List<Long> addedIds = partCaptor.getAllValues().stream().map(ConversationParticipant::getUserId).toList();
        assertTrue(addedIds.containsAll(List.of(6L, 2L, 3L)));
        assertFalse(addedIds.contains(8L), "Unselected peer must NOT be added");
    }

    @Test
    @DisplayName("Edit message updates text and sets edited=true for owner")
    void testEditMessageByOwner() {
        Long convId = 5L;
        Long userId = 6L;
        Long msgId = 20L;

        ConversationParticipant cp = new ConversationParticipant(convId, userId, ParticipantRole.PROVIDER);
        when(participantRepo.findByConversationIdAndUserId(convId, userId)).thenReturn(Optional.of(cp));
        when(participantRepo.findByConversationId(convId)).thenReturn(List.of(cp));

        Message msg = new Message(convId, userId, MessageType.TEXT, "Old text");
        msg.setId(msgId);
        when(messageRepo.findById(msgId)).thenReturn(Optional.of(msg));
        when(messageRepo.save(any(Message.class))).thenAnswer(i -> i.getArgument(0));
        when(reactionRepo.findByMessageIdIn(anyList())).thenReturn(List.of());

        User u = new User();
        u.setId(userId);
        u.setFullName("Rafiul");
        when(userRepo.findById(userId)).thenReturn(Optional.of(u));

        MessageDto dto = conversationService.editMessage(convId, msgId, userId, "Updated text");
        assertTrue(dto.isEdited());
        assertEquals("Updated text", dto.getContent());
        verify(messagingTemplate).convertAndSend(eq("/topic/conversations/5"), any(ChatSocketEventDto.class));
    }

    @Test
    @DisplayName("Delete for everyone clears content and reactions, delete for me hides locally")
    void testDeleteMessages() {
        Long convId = 5L;
        Long userId = 6L;
        Long msgId = 21L;

        ConversationParticipant cp = new ConversationParticipant(convId, userId, ParticipantRole.PROVIDER);
        when(participantRepo.findByConversationIdAndUserId(convId, userId)).thenReturn(Optional.of(cp));
        when(participantRepo.findByConversationId(convId)).thenReturn(List.of(cp));

        Message msg = new Message(convId, userId, MessageType.TEXT, "Secret");
        msg.setId(msgId);
        when(messageRepo.findById(msgId)).thenReturn(Optional.of(msg));
        when(messageRepo.save(any(Message.class))).thenAnswer(i -> i.getArgument(0));
        when(reactionRepo.findByMessageIdIn(anyList())).thenReturn(List.of());

        // Delete for me
        when(hiddenForRepo.existsByMessageIdAndUserId(msgId, userId)).thenReturn(false);
        conversationService.deleteMessage(convId, msgId, userId, false);
        verify(hiddenForRepo).save(any(MessageHiddenFor.class));

        // Delete for everyone
        MessageDto deletedDto = conversationService.deleteMessage(convId, msgId, userId, true);
        assertTrue(deletedDto.isDeletedForEveryone());
        verify(reactionRepo).deleteByMessageId(msgId);
    }

    @Test
    @DisplayName("Non-participant gets 403 AccessDeniedException on getMessages and sendMessage")
    void testNonParticipantAccessDenied() {
        Long convId = 10L;
        Long outsiderId = 999L;

        when(participantRepo.findByConversationIdAndUserId(convId, outsiderId)).thenReturn(Optional.empty());

        assertThrows(AccessDeniedException.class, () -> {
            conversationService.getMessages(convId, outsiderId, 0, 30);
        });

        SendMessageRequest req = new SendMessageRequest("Hello?");
        when(conversationRepo.findById(convId)).thenReturn(Optional.of(new Conversation()));

        assertThrows(AccessDeniedException.class, () -> {
            conversationService.sendMessage(convId, outsiderId, req);
        });
    }

    @Test
    @DisplayName("User who left ride cannot send new messages")
    void testLeftParticipantCannotSendMessage() {
        Long convId = 15L;
        Long leaverId = 4L;

        Conversation conv = new Conversation();
        conv.setId(convId);
        when(conversationRepo.findById(convId)).thenReturn(Optional.of(conv));

        ConversationParticipant cp = new ConversationParticipant(convId, leaverId, ParticipantRole.SEEKER);
        cp.setLeftAt(Instant.now());
        when(participantRepo.findByConversationIdAndUserId(convId, leaverId)).thenReturn(Optional.of(cp));

        SendMessageRequest req = new SendMessageRequest("Still here?");
        assertThrows(AccessDeniedException.class, () -> {
            conversationService.sendMessage(convId, leaverId, req);
        });
    }
}
