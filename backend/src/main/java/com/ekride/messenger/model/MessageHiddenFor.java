package com.ekride.messenger.model;

import jakarta.persistence.*;
import java.time.Instant;

@Entity
@Table(name = "message_hidden_for", uniqueConstraints = {
        @UniqueConstraint(name = "uq_msg_hidden_user", columnNames = {"message_id", "user_id"})
})
public class MessageHiddenFor {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "message_id", nullable = false)
    private Long messageId;

    @Column(name = "user_id", nullable = false)
    private Long userId;

    @Column(name = "hidden_at", nullable = false)
    private Instant hiddenAt = Instant.now();

    public MessageHiddenFor() {}

    public MessageHiddenFor(Long messageId, Long userId) {
        this.messageId = messageId;
        this.userId = userId;
        this.hiddenAt = Instant.now();
    }

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }

    public Long getMessageId() { return messageId; }
    public void setMessageId(Long messageId) { this.messageId = messageId; }

    public Long getUserId() { return userId; }
    public void setUserId(Long userId) { this.userId = userId; }

    public Instant getHiddenAt() { return hiddenAt; }
    public void setHiddenAt(Instant hiddenAt) { this.hiddenAt = hiddenAt; }
}
