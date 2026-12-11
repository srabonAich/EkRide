package com.ekride.messenger.service;

import com.ekride.messenger.dto.*;
import com.ekride.messenger.model.*;
import com.ekride.messenger.repository.*;
import com.ekride.rides.Ride;
import com.ekride.rides.RideRepository;
import com.ekride.users.User;
import com.ekride.users.UserRepository;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.time.Instant;
import java.util.*;

@Service
public class ConversationService {

    private final ConversationRepository conversationRepository;
    private final ConversationParticipantRepository participantRepository;
    private final MessageRepository messageRepository;
    private final MessageAttachmentRepository attachmentRepository;
    private final MessageReactionRepository reactionRepository;
    private final MessageHiddenForRepository hiddenForRepository;
    private final RideRepository rideRepository;
    private final UserRepository userRepository;
    private final SimpMessagingTemplate messagingTemplate;

    public ConversationService(
            ConversationRepository conversationRepository,
            ConversationParticipantRepository participantRepository,
            MessageRepository messageRepository,
            MessageAttachmentRepository attachmentRepository,
            MessageReactionRepository reactionRepository,
            MessageHiddenForRepository hiddenForRepository,
            RideRepository rideRepository,
            UserRepository userRepository,
            SimpMessagingTemplate messagingTemplate) {
        this.conversationRepository = conversationRepository;
        this.participantRepository = participantRepository;
        this.messageRepository = messageRepository;
        this.attachmentRepository = attachmentRepository;
        this.reactionRepository = reactionRepository;
        this.hiddenForRepository = hiddenForRepository;
        this.rideRepository = rideRepository;
        this.userRepository = userRepository;
        this.messagingTemplate = messagingTemplate;
    }

    @Transactional(readOnly = true)
    public List<ConversationSummaryDto> getConversationsForUser(Long userId) {
        List<Conversation> conversations = conversationRepository.findConversationsForUser(userId);
        List<ConversationSummaryDto> result = new ArrayList<>();

        for (Conversation c : conversations) {
            result.add(buildSummary(c, userId));
        }
        return result;
    }

    @Transactional
    public ConversationSummaryDto getConversationByRideId(Long rideId, Long userId) {
        Ride ride = rideRepository.findById(rideId)
                .orElseThrow(() -> new IllegalArgumentException("Ride not found: " + rideId));

        Conversation conversation = conversationRepository.findByRideId(rideId)
                .orElseGet(() -> createConversationForRideInternal(ride));

        // Strict Match-Gating: user must be creator, driver, or selected participant
        boolean isCreator = ride.getCreatorId().equals(userId);
        boolean isDriver = ride.getDriverId() != null && ride.getDriverId().equals(userId);
        Optional<ConversationParticipant> existingPart = participantRepository.findByConversationIdAndUserId(conversation.getId(), userId);

        if (!isCreator && !isDriver && existingPart.isEmpty()) {
            throw new AccessDeniedException("You are not a selected participant in this ride's group chat");
        }

        if (existingPart.isEmpty() && (isCreator || isDriver)) {
            ConversationParticipant cp = new ConversationParticipant(conversation.getId(), userId, ParticipantRole.PROVIDER);
            participantRepository.save(cp);
        }

        return buildSummary(conversation, userId);
    }

    @Transactional(readOnly = true)
    public List<MessageDto> getMessages(Long conversationId, Long userId, int page, int size) {
        ConversationParticipant participant = participantRepository.findByConversationIdAndUserId(conversationId, userId)
                .orElseThrow(() -> new AccessDeniedException("Access denied: You are not a participant in this group chat"));

        PageRequest pageRequest = PageRequest.of(Math.max(0, page), Math.max(1, Math.min(100, size)));
        Page<Message> messagePage;

        if (participant.getLeftAt() != null) {
            messagePage = messageRepository.findVisibleMessagesWithCutoff(conversationId, userId, participant.getLeftAt(), pageRequest);
        } else {
            messagePage = messageRepository.findVisibleMessages(conversationId, userId, pageRequest);
        }

        List<Message> messages = new ArrayList<>(messagePage.getContent());
        Collections.reverse(messages); // Chronological order (oldest -> newest)

        return mapMessagesToDtos(conversationId, messages, userId);
    }

    @Transactional
    public MessageDto sendMessage(Long conversationId, Long userId, SendMessageRequest request) {
        Conversation conversation = conversationRepository.findById(conversationId)
                .orElseThrow(() -> new IllegalArgumentException("Conversation not found: " + conversationId));

        ConversationParticipant participant = participantRepository.findByConversationIdAndUserId(conversationId, userId)
                .orElseThrow(() -> new AccessDeniedException("Access denied: You are not a participant in this group chat"));

        if (!participant.isActive()) {
            throw new AccessDeniedException("You have left this ride and can no longer send messages");
        }

        User sender = userRepository.findById(userId)
                .orElseThrow(() -> new IllegalArgumentException("User not found: " + userId));

        Message message = new Message(conversationId, userId, MessageType.TEXT, request.getContent().trim());
        applyReplyMetadata(message, conversationId, request.getReplyToMessageId());

        Message saved = messageRepository.save(message);

        conversation.setLastMessageAt(saved.getCreatedAt());
        conversation.setUpdatedAt(saved.getCreatedAt());
        conversationRepository.save(conversation);

        participant.setLastReadMessageId(saved.getId());
        participant.setLastReadAt(saved.getCreatedAt());
        participantRepository.save(participant);

        MessageDto dto = buildSingleMessageDto(saved, sender, participant.getRole(), userId);

        messagingTemplate.convertAndSend("/topic/conversations/" + conversationId,
                ChatSocketEventDto.messageEvent("MESSAGE_CREATED", conversationId, dto));

        return dto;
    }

    @Transactional
    public MessageDto sendAttachment(
            Long conversationId,
            Long userId,
            MultipartFile file,
            String caption,
            Long replyToMessageId) throws IOException {

        if (file == null || file.isEmpty()) {
            throw new IllegalArgumentException("File cannot be empty");
        }
        if (file.getSize() > 10 * 1024 * 1024) {
            throw new IllegalArgumentException("File size cannot exceed 10 MB");
        }

        Conversation conversation = conversationRepository.findById(conversationId)
                .orElseThrow(() -> new IllegalArgumentException("Conversation not found: " + conversationId));

        ConversationParticipant participant = participantRepository.findByConversationIdAndUserId(conversationId, userId)
                .orElseThrow(() -> new AccessDeniedException("Access denied: You are not a participant in this group chat"));

        if (!participant.isActive()) {
            throw new AccessDeniedException("You have left this ride and can no longer send attachments");
        }

        User sender = userRepository.findById(userId)
                .orElseThrow(() -> new IllegalArgumentException("User not found: " + userId));

        String originalName = file.getOriginalFilename() != null ? file.getOriginalFilename() : "attachment";
        String contentType = file.getContentType() != null ? file.getContentType() : "application/octet-stream";

        MessageAttachment attachment = new MessageAttachment(
                conversationId,
                userId,
                originalName,
                contentType,
                file.getSize(),
                file.getBytes()
        );
        MessageAttachment savedAttachment = attachmentRepository.save(attachment);

        Message message = new Message(
                conversationId,
                userId,
                MessageType.FILE,
                caption != null ? caption.trim() : ""
        );
        message.setAttachmentId(savedAttachment.getId());
        applyReplyMetadata(message, conversationId, replyToMessageId);
        Message saved = messageRepository.save(message);

        conversation.setLastMessageAt(saved.getCreatedAt());
        conversation.setUpdatedAt(saved.getCreatedAt());
        conversationRepository.save(conversation);

        participant.setLastReadMessageId(saved.getId());
        participant.setLastReadAt(saved.getCreatedAt());
        participantRepository.save(participant);

        MessageDto dto = buildSingleMessageDto(saved, sender, participant.getRole(), userId);

        messagingTemplate.convertAndSend("/topic/conversations/" + conversationId,
                ChatSocketEventDto.messageEvent("MESSAGE_CREATED", conversationId, dto));

        return dto;
    }

    @Transactional
    public MessageDto editMessage(Long conversationId, Long messageId, Long userId, String newContent) {
        participantRepository.findByConversationIdAndUserId(conversationId, userId)
                .filter(ConversationParticipant::isActive)
                .orElseThrow(() -> new AccessDeniedException("Access denied"));

        Message message = messageRepository.findById(messageId)
                .orElseThrow(() -> new IllegalArgumentException("Message not found"));

        if (!message.getConversationId().equals(conversationId)) {
            throw new IllegalArgumentException("Message does not belong to this conversation");
        }
        if (message.getSenderId() == null || !message.getSenderId().equals(userId)) {
            throw new AccessDeniedException("You can only edit your own messages");
        }
        if (message.isDeletedForEveryone()) {
            throw new IllegalStateException("Cannot edit a deleted message");
        }

        message.setContent(newContent.trim());
        message.setEdited(true);
        message.setEditedAt(Instant.now());
        Message saved = messageRepository.save(message);

        User sender = userRepository.findById(userId).orElse(null);
        ParticipantRole role = participantRepository.findByConversationIdAndUserId(conversationId, userId)
                .map(ConversationParticipant::getRole).orElse(ParticipantRole.SEEKER);

        MessageDto dto = buildSingleMessageDto(saved, sender, role, userId);

        messagingTemplate.convertAndSend("/topic/conversations/" + conversationId,
                ChatSocketEventDto.messageEvent("MESSAGE_EDITED", conversationId, dto));

        return dto;
    }

    @Transactional
    public MessageDto deleteMessage(Long conversationId, Long messageId, Long userId, boolean forEveryone) {
        participantRepository.findByConversationIdAndUserId(conversationId, userId)
                .orElseThrow(() -> new AccessDeniedException("Access denied"));

        Message message = messageRepository.findById(messageId)
                .orElseThrow(() -> new IllegalArgumentException("Message not found"));

        if (!message.getConversationId().equals(conversationId)) {
            throw new IllegalArgumentException("Message does not belong to this conversation");
        }

        if (forEveryone) {
            if (message.getSenderId() == null || !message.getSenderId().equals(userId)) {
                throw new AccessDeniedException("You can only delete your own messages for everyone");
            }
            message.setDeletedForEveryone(true);
            message.setDeletedByUserId(userId);
            message.setContent("This message was deleted");
            message.setEdited(false);
            message.setReplyToMessageId(null);
            message.setReplyToSenderName(null);
            message.setReplyToText(null);
            message.setAttachmentId(null);
            Message saved = messageRepository.save(message);

            reactionRepository.deleteByMessageId(messageId);

            User sender = userRepository.findById(userId).orElse(null);
            ParticipantRole role = participantRepository.findByConversationIdAndUserId(conversationId, userId)
                    .map(ConversationParticipant::getRole).orElse(ParticipantRole.SEEKER);
            MessageDto dto = buildSingleMessageDto(saved, sender, role, userId);

            messagingTemplate.convertAndSend("/topic/conversations/" + conversationId,
                    ChatSocketEventDto.messageEvent("MESSAGE_DELETED", conversationId, dto));
            return dto;
        } else {
            if (!hiddenForRepository.existsByMessageIdAndUserId(messageId, userId)) {
                hiddenForRepository.save(new MessageHiddenFor(messageId, userId));
            }
            return null;
        }
    }

    @Transactional
    public MessageDto toggleReaction(Long conversationId, Long messageId, Long userId, String emoji) {
        participantRepository.findByConversationIdAndUserId(conversationId, userId)
                .filter(ConversationParticipant::isActive)
                .orElseThrow(() -> new AccessDeniedException("Access denied"));

        Message message = messageRepository.findById(messageId)
                .orElseThrow(() -> new IllegalArgumentException("Message not found"));

        if (!message.getConversationId().equals(conversationId) || message.isDeletedForEveryone()) {
            throw new IllegalArgumentException("Cannot react to this message");
        }

        Optional<MessageReaction> existing = reactionRepository.findByMessageIdAndUserId(messageId, userId);
        if (existing.isPresent()) {
            MessageReaction mr = existing.get();
            if (mr.getEmoji().equals(emoji)) {
                reactionRepository.delete(mr);
            } else {
                mr.setEmoji(emoji);
                reactionRepository.save(mr);
            }
        } else {
            reactionRepository.save(new MessageReaction(messageId, userId, emoji));
        }

        List<MessageDto> mapped = mapMessagesToDtos(conversationId, List.of(message), userId);
        MessageDto dto = mapped.get(0);

        messagingTemplate.convertAndSend("/topic/conversations/" + conversationId,
                ChatSocketEventDto.messageEvent("REACTION_UPDATED", conversationId, dto));

        return dto;
    }

    @Transactional
    public MessageDto removeReaction(Long conversationId, Long messageId, Long userId) {
        participantRepository.findByConversationIdAndUserId(conversationId, userId)
                .orElseThrow(() -> new AccessDeniedException("Access denied"));

        Message message = messageRepository.findById(messageId)
                .orElseThrow(() -> new IllegalArgumentException("Message not found"));

        reactionRepository.deleteByMessageIdAndUserId(messageId, userId);

        List<MessageDto> mapped = mapMessagesToDtos(conversationId, List.of(message), userId);
        MessageDto dto = mapped.get(0);

        messagingTemplate.convertAndSend("/topic/conversations/" + conversationId,
                ChatSocketEventDto.messageEvent("REACTION_UPDATED", conversationId, dto));

        return dto;
    }

    @Transactional(readOnly = true)
    public MessageAttachment getAttachmentForUser(Long attachmentId, Long userId) {
        MessageAttachment attachment = attachmentRepository.findById(attachmentId)
                .orElseThrow(() -> new IllegalArgumentException("Attachment not found"));

        participantRepository.findByConversationIdAndUserId(attachment.getConversationId(), userId)
                .orElseThrow(() -> new AccessDeniedException("Access denied to this attachment"));

        return attachment;
    }

    @Transactional
    public void markAsRead(Long conversationId, Long userId) {
        ConversationParticipant participant = participantRepository.findByConversationIdAndUserId(conversationId, userId)
                .orElseThrow(() -> new AccessDeniedException("You are not a participant in this group chat"));

        Optional<Message> latest = messageRepository.findTopByConversationIdOrderByCreatedAtDesc(conversationId);
        latest.ifPresent(message -> {
            Long prevRead = participant.getLastReadMessageId();
            if (prevRead == null || !prevRead.equals(message.getId())) {
                participant.setLastReadMessageId(message.getId());
                participant.setLastReadAt(Instant.now());
                participantRepository.save(participant);

                messagingTemplate.convertAndSend("/topic/conversations/" + conversationId,
                        ChatSocketEventDto.readEvent(conversationId, userId, message.getId()));
            }
        });
    }

    // --- Group Chat Lifecycle Hooks (Group Chat Only, Selected Riders Only) ---

    @Transactional
    public Conversation createConversationForRide(Ride ride) {
        return conversationRepository.findByRideId(ride.getId())
                .orElseGet(() -> createConversationForRideInternal(ride));
    }

    @Transactional
    public Conversation createGroupConversationWithSelectedParticipants(
            Ride ride,
            Long creatorId,
            List<Long> selectedPassengerIds,
            String customTitle) {

        Conversation conv = conversationRepository.findByRideId(ride.getId()).orElse(null);
        if (conv == null) {
            String title = buildDefaultGroupTitle(ride, customTitle);
            conv = new Conversation(ride.getId(), title);
            conv = conversationRepository.save(conv);
        }

        // 1. Add ride creator/booker as PROVIDER (Host)
        if (participantRepository.findByConversationIdAndUserId(conv.getId(), creatorId).isEmpty()) {
            participantRepository.save(new ConversationParticipant(conv.getId(), creatorId, ParticipantRole.PROVIDER));
        }

        // 2. Add ONLY selected peers (up to 5 peers so total group size is 2-6 people)
        List<String> addedNames = new ArrayList<>();
        if (selectedPassengerIds != null) {
            Set<Long> uniqueIds = new LinkedHashSet<>(selectedPassengerIds);
            for (Long peerId : uniqueIds) {
                if (peerId == null || peerId.equals(creatorId)) continue;
                User peer = userRepository.findById(peerId).orElse(null);
                if (peer == null) continue;

                Optional<ConversationParticipant> existing = participantRepository.findByConversationIdAndUserId(conv.getId(), peerId);
                if (existing.isEmpty()) {
                    participantRepository.save(new ConversationParticipant(conv.getId(), peerId, ParticipantRole.SEEKER));
                } else {
                    ConversationParticipant cp = existing.get();
                    cp.setLeftAt(null);
                    participantRepository.save(cp);
                }
                addedNames.add(peer.getFullName());
            }
        }

        // 3. Add driver if assigned
        if (ride.getDriverId() != null && !ride.getDriverId().equals(creatorId)) {
            if (participantRepository.findByConversationIdAndUserId(conv.getId(), ride.getDriverId()).isEmpty()) {
                participantRepository.save(new ConversationParticipant(conv.getId(), ride.getDriverId(), ParticipantRole.PROVIDER));
            }
        }

        User creator = userRepository.findById(creatorId).orElse(null);
        String creatorName = creator != null ? creator.getFullName() : "Host";

        String sysText;
        if (addedNames.isEmpty()) {
            sysText = creatorName + " created the ride group chat. Waiting for matched riders to join.";
        } else {
            sysText = "Ride group created by " + creatorName + " with selected riders: " + String.join(", ", addedNames) + ".";
        }

        Message sysMsg = new Message(conv.getId(), null, MessageType.SYSTEM, sysText);
        Message savedSys = messageRepository.save(sysMsg);
        conv.setLastMessageAt(savedSys.getCreatedAt());
        conv.setUpdatedAt(savedSys.getCreatedAt());
        conversationRepository.save(conv);

        return conv;
    }

    private Conversation createConversationForRideInternal(Ride ride) {
        String title = buildDefaultGroupTitle(ride, null);
        Conversation conv = new Conversation(ride.getId(), title);
        conv = conversationRepository.save(conv);

        // Add creator as PROVIDER
        ConversationParticipant creatorPart = new ConversationParticipant(conv.getId(), ride.getCreatorId(), ParticipantRole.PROVIDER);
        participantRepository.save(creatorPart);

        int seats = ride.getTotalSeats() != null ? ride.getTotalSeats() : 4;
        Message sysMsg = new Message(conv.getId(), null, MessageType.SYSTEM,
                "Group chat opened for " + seats + "-seat ride (" + title + ").");
        messageRepository.save(sysMsg);

        return conv;
    }

    @Transactional
    public void addParticipantToRide(Long rideId, Long passengerId) {
        Ride ride = rideRepository.findById(rideId).orElse(null);
        if (ride == null) return;

        Conversation conv = createConversationForRide(ride);
        conv.setType(ConversationType.GROUP);

        User passenger = userRepository.findById(passengerId).orElse(null);
        String name = (passenger != null) ? passenger.getFullName() : "Student #" + passengerId;

        Optional<ConversationParticipant> existing = participantRepository.findByConversationIdAndUserId(conv.getId(), passengerId);
        if (existing.isPresent()) {
            ConversationParticipant cp = existing.get();
            cp.setLeftAt(null);
            cp.setJoinedAt(Instant.now());
            participantRepository.save(cp);
        } else {
            ConversationParticipant cp = new ConversationParticipant(conv.getId(), passengerId, ParticipantRole.SEEKER);
            participantRepository.save(cp);
        }

        conv.setLastMessageAt(Instant.now());
        conv.setUpdatedAt(Instant.now());
        conversationRepository.save(conv);

        Message sysMsg = new Message(conv.getId(), null, MessageType.SYSTEM, name + " joined the ride group.");
        Message savedSysMsg = messageRepository.save(sysMsg);

        MessageDto sysDto = MessageDto.fromEntity(savedSysMsg, null, null);
        messagingTemplate.convertAndSend("/topic/conversations/" + conv.getId(),
                ChatSocketEventDto.messageEvent("MESSAGE_CREATED", conv.getId(), sysDto));
    }

    @Transactional
    public void removeParticipantFromRide(Long rideId, Long passengerId) {
        Conversation conv = conversationRepository.findByRideId(rideId).orElse(null);
        if (conv == null) return;

        User passenger = userRepository.findById(passengerId).orElse(null);
        String name = (passenger != null) ? passenger.getFullName() : "Student #" + passengerId;

        participantRepository.findByConversationIdAndUserId(conv.getId(), passengerId).ifPresent(cp -> {
            cp.setLeftAt(Instant.now());
            participantRepository.save(cp);
        });

        Message sysMsg = new Message(conv.getId(), null, MessageType.SYSTEM, name + " left the ride group.");
        Message savedSysMsg = messageRepository.save(sysMsg);

        conv.setLastMessageAt(Instant.now());
        conv.setUpdatedAt(Instant.now());
        conversationRepository.save(conv);

        MessageDto sysDto = MessageDto.fromEntity(savedSysMsg, null, null);
        messagingTemplate.convertAndSend("/topic/conversations/" + conv.getId(),
                ChatSocketEventDto.messageEvent("MESSAGE_CREATED", conv.getId(), sysDto));
    }

    public boolean isUserActiveParticipant(Long conversationId, Long userId) {
        return participantRepository.existsByConversationIdAndUserIdAndLeftAtIsNull(conversationId, userId);
    }

    // --- Helpers ---

    private String buildDefaultGroupTitle(Ride ride, String customTitle) {
        if (customTitle != null && !customTitle.isBlank()) {
            return customTitle.trim();
        }
        String originShort = ride.getOriginAddress() != null && !ride.getOriginAddress().isBlank()
                ? ride.getOriginAddress().split(",")[0].trim() : "Origin";
        String destShort = ride.getDestinationAddress() != null && !ride.getDestinationAddress().isBlank()
                ? ride.getDestinationAddress().split(",")[0].trim() : "Destination";
        return originShort + " → " + destShort;
    }

    private void applyReplyMetadata(Message message, Long conversationId, Long replyToMessageId) {
        if (replyToMessageId == null) return;
        messageRepository.findById(replyToMessageId).ifPresent(target -> {
            if (target.getConversationId().equals(conversationId) && !target.isDeletedForEveryone()) {
                message.setReplyToMessageId(target.getId());
                if (target.getSenderId() != null) {
                    User repliedUser = userRepository.findById(target.getSenderId()).orElse(null);
                    message.setReplyToSenderName(repliedUser != null ? repliedUser.getFullName() : "Member");
                } else {
                    message.setReplyToSenderName("System");
                }
                String snippet = target.getContent();
                if ((snippet == null || snippet.isBlank()) && target.getAttachmentId() != null) {
                    snippet = "Attachment";
                }
                if (snippet != null && snippet.length() > 200) {
                    snippet = snippet.substring(0, 200);
                }
                message.setReplyToText(snippet);
            }
        });
    }

    private List<MessageDto> mapMessagesToDtos(Long conversationId, List<Message> messages, Long currentUserId) {
        if (messages.isEmpty()) return new ArrayList<>();

        Map<Long, User> userCache = new HashMap<>();
        Map<Long, ParticipantRole> roleCache = new HashMap<>();
        List<ConversationParticipant> allParts = participantRepository.findByConversationId(conversationId);

        long maxOtherReadId = 0L;
        for (ConversationParticipant cp : allParts) {
            roleCache.put(cp.getUserId(), cp.getRole());
            userRepository.findById(cp.getUserId()).ifPresent(u -> userCache.put(u.getId(), u));
            if (!cp.getUserId().equals(currentUserId) && cp.getLastReadMessageId() != null) {
                maxOtherReadId = Math.max(maxOtherReadId, cp.getLastReadMessageId());
            }
        }

        List<Long> messageIds = messages.stream().map(Message::getId).toList();
        List<MessageReaction> allReactions = reactionRepository.findByMessageIdIn(messageIds);
        Map<Long, List<ReactionDto>> reactionMap = new HashMap<>();
        for (MessageReaction r : allReactions) {
            User ru = userCache.computeIfAbsent(r.getUserId(), uid -> userRepository.findById(uid).orElse(null));
            String uName = ru != null ? ru.getFullName() : "Member";
            reactionMap.computeIfAbsent(r.getMessageId(), k -> new ArrayList<>())
                    .add(new ReactionDto(r.getEmoji(), r.getUserId(), uName));
        }

        Map<Long, AttachmentDto> attachmentMap = new HashMap<>();
        for (Message m : messages) {
            if (!m.isDeletedForEveryone() && m.getAttachmentId() != null) {
                attachmentRepository.findById(m.getAttachmentId()).ifPresent(att -> {
                    attachmentMap.put(att.getId(), new AttachmentDto(
                            att.getId(),
                            att.getFileName(),
                            att.getContentType(),
                            att.getFileSize(),
                            "/api/v1/conversations/attachments/" + att.getId()
                    ));
                });
            }
        }

        List<MessageDto> dtoList = new ArrayList<>();
        for (Message m : messages) {
            String senderName = null;
            String senderEmail = null;
            String senderPhotoUrl = null;
            ParticipantRole senderRole = null;
            if (m.getSenderId() != null) {
                User u = userCache.get(m.getSenderId());
                senderName = u != null ? u.getFullName() : "Student #" + m.getSenderId();
                senderEmail = u != null ? u.getEmail() : null;
                if (u != null) {
                    senderPhotoUrl = (u.getProfilePhotoUrl() != null && !u.getProfilePhotoUrl().isBlank())
                            ? u.getProfilePhotoUrl()
                            : u.getAvatarUrl();
                }
                senderRole = roleCache.get(m.getSenderId());
            }

            String status = (m.getId() != null && m.getId() <= maxOtherReadId) ? "read" : "unread";
            AttachmentDto attDto = m.getAttachmentId() != null ? attachmentMap.get(m.getAttachmentId()) : null;
            List<ReactionDto> reacts = reactionMap.getOrDefault(m.getId(), new ArrayList<>());

            dtoList.add(MessageDto.fromEntity(m, senderName, senderEmail, senderPhotoUrl, senderRole, status, attDto, reacts));
        }
        return dtoList;
    }

    /**
     * Broadcasts updated participant profile details (including profilePhotoUrl) to all active
     * group chats the user belongs to so open browser tabs refresh immediately.
     */
    @Transactional(readOnly = true)
    public void broadcastParticipantProfileUpdated(Long userId) {
        if (userId == null) return;
        List<ConversationParticipant> memberships = participantRepository.findByUserIdAndLeftAtIsNull(userId);
        for (ConversationParticipant membership : memberships) {
            Long convId = membership.getConversationId();
            List<ConversationParticipant> participants = participantRepository.findByConversationId(convId);
            List<ParticipantDto> dtos = new ArrayList<>();
            for (ConversationParticipant cp : participants) {
                User u = userRepository.findById(cp.getUserId()).orElse(null);
                dtos.add(ParticipantDto.fromEntity(cp, u));
            }
            messagingTemplate.convertAndSend(
                    "/topic/conversations/" + convId,
                    ChatSocketEventDto.participantEvent(convId, dtos));
        }
    }

    private MessageDto buildSingleMessageDto(Message m, User sender, ParticipantRole role, Long viewerId) {
        List<MessageDto> list = mapMessagesToDtos(m.getConversationId(), List.of(m), viewerId);
        return list.isEmpty() ? MessageDto.fromEntity(m, sender != null ? sender.getFullName() : null, role) : list.get(0);
    }

    private ConversationSummaryDto buildSummary(Conversation c, Long currentUserId) {
        ConversationSummaryDto summary = new ConversationSummaryDto();
        summary.setId(c.getId());
        summary.setRideId(c.getRideId());
        summary.setType(ConversationType.GROUP);
        summary.setStatus(c.getStatus());
        summary.setLastMessageAt(c.getLastMessageAt());

        rideRepository.findById(c.getRideId()).ifPresent(ride -> {
            summary.setRideContext(RideContextDto.fromRide(ride));
            summary.setTitle(c.getTitle() != null && !c.getTitle().isBlank()
                    ? c.getTitle()
                    : buildDefaultGroupTitle(ride, null));
        });
        if (summary.getTitle() == null || summary.getTitle().isBlank()) {
            summary.setTitle(c.getTitle() != null ? c.getTitle() : "Ride Group #" + c.getRideId());
        }

        List<ConversationParticipant> participants = participantRepository.findByConversationId(c.getId());
        List<ParticipantDto> participantDtos = new ArrayList<>();
        ConversationParticipant currentUserPart = null;

        for (ConversationParticipant cp : participants) {
            if (cp.getUserId().equals(currentUserId)) {
                currentUserPart = cp;
            }
            User u = userRepository.findById(cp.getUserId()).orElse(null);
            participantDtos.add(ParticipantDto.fromEntity(cp, u));
        }
        summary.setParticipants(participantDtos);

        if (currentUserPart != null) {
            Long lastReadId = currentUserPart.getLastReadMessageId();
            if (lastReadId == null) {
                summary.setUnreadCount(messageRepository.countAllUnreadForUser(c.getId(), currentUserId));
            } else {
                summary.setUnreadCount(messageRepository.countUnreadMessagesForUser(c.getId(), lastReadId, currentUserId));
            }
        }

        List<Message> latestList = messageRepository.findLatestVisibleMessages(c.getId(), currentUserId, PageRequest.of(0, 1));
        if (!latestList.isEmpty()) {
            List<MessageDto> mapped = mapMessagesToDtos(c.getId(), List.of(latestList.get(0)), currentUserId);
            if (!mapped.isEmpty()) {
                summary.setLastMessage(mapped.get(0));
            }
        }

        return summary;
    }
}
