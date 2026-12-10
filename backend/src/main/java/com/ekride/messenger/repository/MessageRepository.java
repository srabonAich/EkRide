package com.ekride.messenger.repository;

import com.ekride.messenger.model.Message;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

@Repository
public interface MessageRepository extends JpaRepository<Message, Long> {
    @Query("SELECT m FROM Message m WHERE m.conversationId = :convId " +
           "AND m.id NOT IN (SELECT h.messageId FROM MessageHiddenFor h WHERE h.userId = :userId) " +
           "ORDER BY m.createdAt DESC")
    Page<Message> findVisibleMessages(@Param("convId") Long convId, @Param("userId") Long userId, Pageable pageable);

    @Query("SELECT m FROM Message m WHERE m.conversationId = :convId " +
           "AND (:cutoff IS NULL OR m.createdAt <= :cutoff) " +
           "AND m.id NOT IN (SELECT h.messageId FROM MessageHiddenFor h WHERE h.userId = :userId) " +
           "ORDER BY m.createdAt DESC")
    Page<Message> findVisibleMessagesWithCutoff(
            @Param("convId") Long convId,
            @Param("userId") Long userId,
            @Param("cutoff") Instant cutoff,
            Pageable pageable);

    @Query("SELECT m FROM Message m WHERE m.conversationId = :convId " +
           "AND m.id NOT IN (SELECT h.messageId FROM MessageHiddenFor h WHERE h.userId = :userId) " +
           "ORDER BY m.createdAt DESC")
    List<Message> findLatestVisibleMessages(@Param("convId") Long convId, @Param("userId") Long userId, Pageable pageable);

    Optional<Message> findTopByConversationIdOrderByCreatedAtDesc(Long conversationId);

    @Query("SELECT COUNT(m) FROM Message m WHERE m.conversationId = :convId AND m.id > :lastReadId " +
           "AND (m.senderId IS NULL OR m.senderId <> :userId) " +
           "AND m.id NOT IN (SELECT h.messageId FROM MessageHiddenFor h WHERE h.userId = :userId)")
    long countUnreadMessagesForUser(@Param("convId") Long convId, @Param("lastReadId") Long lastReadId, @Param("userId") Long userId);

    @Query("SELECT COUNT(m) FROM Message m WHERE m.conversationId = :convId " +
           "AND (m.senderId IS NULL OR m.senderId <> :userId) " +
           "AND m.id NOT IN (SELECT h.messageId FROM MessageHiddenFor h WHERE h.userId = :userId)")
    long countAllUnreadForUser(@Param("convId") Long convId, @Param("userId") Long userId);

    long countByConversationId(Long convId);
}
