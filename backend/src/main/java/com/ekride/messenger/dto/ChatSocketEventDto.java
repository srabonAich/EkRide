package com.ekride.messenger.dto;

import java.util.List;

public class ChatSocketEventDto {
    private String eventType; // MESSAGE_CREATED, MESSAGE_EDITED, MESSAGE_DELETED, REACTION_UPDATED, MESSAGES_READ, PARTICIPANT_UPDATED
    private Long conversationId;
    private MessageDto message;
    private Long readByUserId;
    private Long readUpToMessageId;
    private List<ParticipantDto> participants;

    public ChatSocketEventDto() {}

    public static ChatSocketEventDto messageEvent(String eventType, Long conversationId, MessageDto message) {
        ChatSocketEventDto evt = new ChatSocketEventDto();
        evt.setEventType(eventType);
        evt.setConversationId(conversationId);
        evt.setMessage(message);
        return evt;
    }

    public static ChatSocketEventDto readEvent(Long conversationId, Long readByUserId, Long readUpToMessageId) {
        ChatSocketEventDto evt = new ChatSocketEventDto();
        evt.setEventType("MESSAGES_READ");
        evt.setConversationId(conversationId);
        evt.setReadByUserId(readByUserId);
        evt.setReadUpToMessageId(readUpToMessageId);
        return evt;
    }

    public static ChatSocketEventDto participantEvent(Long conversationId, List<ParticipantDto> participants) {
        ChatSocketEventDto evt = new ChatSocketEventDto();
        evt.setEventType("PARTICIPANT_UPDATED");
        evt.setConversationId(conversationId);
        evt.setParticipants(participants);
        return evt;
    }

    public String getEventType() { return eventType; }
    public void setEventType(String eventType) { this.eventType = eventType; }

    public Long getConversationId() { return conversationId; }
    public void setConversationId(Long conversationId) { this.conversationId = conversationId; }

    public MessageDto getMessage() { return message; }
    public void setMessage(MessageDto message) { this.message = message; }

    public Long getReadByUserId() { return readByUserId; }
    public void setReadByUserId(Long readByUserId) { this.readByUserId = readByUserId; }

    public Long getReadUpToMessageId() { return readUpToMessageId; }
    public void setReadUpToMessageId(Long readUpToMessageId) { this.readUpToMessageId = readUpToMessageId; }

    public List<ParticipantDto> getParticipants() { return participants; }
    public void setParticipants(List<ParticipantDto> participants) { this.participants = participants; }
}
