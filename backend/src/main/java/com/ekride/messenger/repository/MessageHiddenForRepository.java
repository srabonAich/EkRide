package com.ekride.messenger.repository;

import com.ekride.messenger.model.MessageHiddenFor;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface MessageHiddenForRepository extends JpaRepository<MessageHiddenFor, Long> {
    boolean existsByMessageIdAndUserId(Long messageId, Long userId);

    @Query("SELECT h.messageId FROM MessageHiddenFor h WHERE h.userId = :userId AND h.messageId IN :messageIds")
    List<Long> findHiddenMessageIds(@Param("userId") Long userId, @Param("messageIds") List<Long> messageIds);
}
