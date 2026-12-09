package com.ekride.messenger.service;

import com.ekride.users.UserRepository;
import org.springframework.context.event.EventListener;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.stereotype.Component;
import org.springframework.web.socket.messaging.SessionConnectedEvent;
import org.springframework.web.socket.messaging.SessionDisconnectEvent;

import java.security.Principal;
import java.time.Instant;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;

@Component
public class PresenceEventListener {

    private final UserRepository userRepository;
    private final SimpMessagingTemplate messagingTemplate;
    private final ConcurrentHashMap<Long, Set<String>> activeSessions = new ConcurrentHashMap<>();

    public PresenceEventListener(UserRepository userRepository, SimpMessagingTemplate messagingTemplate) {
        this.userRepository = userRepository;
        this.messagingTemplate = messagingTemplate;
    }

    @EventListener
    public void handleWebSocketConnectListener(SessionConnectedEvent event) {
        StompHeaderAccessor accessor = StompHeaderAccessor.wrap(event.getMessage());
        Principal user = accessor.getUser();
        String sessionId = accessor.getSessionId();
        if (user == null || sessionId == null) return;

        try {
            Long userId = Long.valueOf(user.getName());
            activeSessions.computeIfAbsent(userId, k -> ConcurrentHashMap.newKeySet()).add(sessionId);
            updatePresence(userId, true);
        } catch (NumberFormatException ignored) {}
    }

    @EventListener
    public void handleWebSocketDisconnectListener(SessionDisconnectEvent event) {
        StompHeaderAccessor accessor = StompHeaderAccessor.wrap(event.getMessage());
        Principal user = accessor.getUser();
        String sessionId = accessor.getSessionId();
        if (user == null || sessionId == null) return;

        try {
            Long userId = Long.valueOf(user.getName());
            Set<String> sessions = activeSessions.get(userId);
            if (sessions != null) {
                sessions.remove(sessionId);
                if (sessions.isEmpty()) {
                    activeSessions.remove(userId);
                    updatePresence(userId, false);
                }
            } else {
                updatePresence(userId, false);
            }
        } catch (NumberFormatException ignored) {}
    }

    private void updatePresence(Long userId, boolean online) {
        Instant now = Instant.now();
        userRepository.findById(userId).ifPresent(u -> {
            u.setOnline(online);
            u.setLastSeenAt(now);
            userRepository.save(u);
        });
        messagingTemplate.convertAndSend("/topic/presence", Map.of(
                "userId", userId,
                "online", online,
                "lastSeenAt", now.toString()
        ));
    }
}
