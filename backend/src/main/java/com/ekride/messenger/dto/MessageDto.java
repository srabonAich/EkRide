package com.ekride.messenger.dto;

import com.ekride.messenger.model.Message;
import com.ekride.messenger.model.MessageType;
import com.ekride.messenger.model.ParticipantRole;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;

public class MessageDto {
    private Long id;
    private Long conversationId;
    private Long senderId;
    private String senderName;
    private String senderEmail;
    private String senderProfilePhotoUrl;
    private ParticipantRole senderRole;
    private MessageType messageType;
    private String content;
    private boolean edited;
    private Instant editedAt;
    private boolean deletedForEveryone;
    private Long deletedByUserId;
    private String status; // "read" | "unread"
    private ReplyPreviewDto replyTo;
    private AttachmentDto file;
    private List<ReactionDto> reactions = new ArrayList<>();
    private Instant createdAt;

    public MessageDto() {}

    public static MessageDto fromEntity(
            Message message,
            String senderName,
            String senderEmail,
            ParticipantRole senderRole,
            String status,
            AttachmentDto file,
            List<ReactionDto> reactions) {
        return fromEntity(message, senderName, senderEmail, null, senderRole, status, file, reactions);
    }

    public static MessageDto fromEntity(
            Message message,
            String senderName,
            String senderEmail,
            String senderProfilePhotoUrl,
            ParticipantRole senderRole,
            String status,
            AttachmentDto file,
            List<ReactionDto> reactions) {
        MessageDto dto = new MessageDto();
        dto.setId(message.getId());
        dto.setConversationId(message.getConversationId());
        dto.setSenderId(message.getSenderId());
        dto.setSenderName(senderName);
        dto.setSenderEmail(senderEmail);
        dto.setSenderProfilePhotoUrl(senderProfilePhotoUrl);
        dto.setSenderRole(senderRole);
        dto.setMessageType(message.getMessageType());
        dto.setContent(message.getContent() != null ? message.getContent() : "");
        dto.setEdited(message.isEdited());
        dto.setEditedAt(message.getEditedAt());
        dto.setDeletedForEveryone(message.isDeletedForEveryone());
        dto.setDeletedByUserId(message.getDeletedByUserId());
        dto.setStatus(status != null ? status : "unread");
        dto.setCreatedAt(message.getCreatedAt());

        if (!message.isDeletedForEveryone()) {
            if (message.getReplyToMessageId() != null) {
                dto.setReplyTo(new ReplyPreviewDto(
                        message.getReplyToMessageId(),
                        message.getReplyToText() != null ? message.getReplyToText() : "",
                        message.getReplyToSenderName() != null ? message.getReplyToSenderName() : "Member"
                ));
            }
            dto.setFile(file);
            dto.setReactions(reactions != null ? reactions : new ArrayList<>());
        } else {
            dto.setFile(null);
            dto.setReplyTo(null);
            dto.setReactions(new ArrayList<>());
        }
        return dto;
    }

    public static MessageDto fromEntity(Message message, String senderName, ParticipantRole senderRole) {
        return fromEntity(message, senderName, null, senderRole, "unread", null, new ArrayList<>());
    }

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }

    public Long getConversationId() { return conversationId; }
    public void setConversationId(Long conversationId) { this.conversationId = conversationId; }

    public Long getSenderId() { return senderId; }
    public void setSenderId(Long senderId) { this.senderId = senderId; }

    public String getSenderName() { return senderName; }
    public void setSenderName(String senderName) { this.senderName = senderName; }

    public String getSenderEmail() { return senderEmail; }
    public void setSenderEmail(String senderEmail) { this.senderEmail = senderEmail; }

    public String getSenderProfilePhotoUrl() { return senderProfilePhotoUrl; }
    public void setSenderProfilePhotoUrl(String senderProfilePhotoUrl) { this.senderProfilePhotoUrl = senderProfilePhotoUrl; }

    public ParticipantRole getSenderRole() { return senderRole; }
    public void setSenderRole(ParticipantRole senderRole) { this.senderRole = senderRole; }

    public MessageType getMessageType() { return messageType; }
    public void setMessageType(MessageType messageType) { this.messageType = messageType; }

    public String getContent() { return content; }
    public void setContent(String content) { this.content = content; }

    public boolean isEdited() { return edited; }
    public void setEdited(boolean edited) { this.edited = edited; }

    public Instant getEditedAt() { return editedAt; }
    public void setEditedAt(Instant editedAt) { this.editedAt = editedAt; }

    public boolean isDeletedForEveryone() { return deletedForEveryone; }
    public void setDeletedForEveryone(boolean deletedForEveryone) { this.deletedForEveryone = deletedForEveryone; }

    public Long getDeletedByUserId() { return deletedByUserId; }
    public void setDeletedByUserId(Long deletedByUserId) { this.deletedByUserId = deletedByUserId; }

    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }

    public ReplyPreviewDto getReplyTo() { return replyTo; }
    public void setReplyTo(ReplyPreviewDto replyTo) { this.replyTo = replyTo; }

    public AttachmentDto getFile() { return file; }
    public void setFile(AttachmentDto file) { this.file = file; }

    public List<ReactionDto> getReactions() { return reactions; }
    public void setReactions(List<ReactionDto> reactions) { this.reactions = reactions; }

    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }
}
