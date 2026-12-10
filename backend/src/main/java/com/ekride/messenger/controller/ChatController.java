package com.ekride.messenger.controller;

import com.ekride.common.ApiResponse;
import com.ekride.messenger.dto.*;
import com.ekride.messenger.model.MessageAttachment;
import com.ekride.messenger.service.ConversationService;
import com.ekride.security.CustomUserDetails;
import jakarta.validation.Valid;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.messaging.handler.annotation.DestinationVariable;
import org.springframework.messaging.handler.annotation.MessageMapping;
import org.springframework.messaging.handler.annotation.Payload;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.security.Principal;
import java.util.List;

@RestController
@RequestMapping("/api/v1/conversations")
public class ChatController {

    private final ConversationService conversationService;

    public ChatController(ConversationService conversationService) {
        this.conversationService = conversationService;
    }

    @GetMapping
    public ResponseEntity<ApiResponse<List<ConversationSummaryDto>>> getMyConversations(
            @AuthenticationPrincipal CustomUserDetails userDetails) {
        List<ConversationSummaryDto> list = conversationService.getConversationsForUser(userDetails.getId());
        return ResponseEntity.ok(ApiResponse.ok("Conversations loaded", list));
    }

    @GetMapping("/by-ride/{rideId}")
    public ResponseEntity<ApiResponse<ConversationSummaryDto>> getConversationByRide(
            @PathVariable Long rideId,
            @AuthenticationPrincipal CustomUserDetails userDetails) {
        ConversationSummaryDto dto = conversationService.getConversationByRideId(rideId, userDetails.getId());
        return ResponseEntity.ok(ApiResponse.ok("Conversation loaded", dto));
    }

    @GetMapping("/{conversationId}/messages")
    public ResponseEntity<ApiResponse<List<MessageDto>>> getMessages(
            @PathVariable Long conversationId,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "50") int size,
            @AuthenticationPrincipal CustomUserDetails userDetails) {
        List<MessageDto> messages = conversationService.getMessages(conversationId, userDetails.getId(), page, size);
        return ResponseEntity.ok(ApiResponse.ok("Messages loaded", messages));
    }

    @PostMapping("/{conversationId}/messages")
    public ResponseEntity<ApiResponse<MessageDto>> sendMessageRest(
            @PathVariable Long conversationId,
            @Valid @RequestBody SendMessageRequest request,
            @AuthenticationPrincipal CustomUserDetails userDetails) {
        MessageDto dto = conversationService.sendMessage(conversationId, userDetails.getId(), request);
        return ResponseEntity.ok(ApiResponse.ok("Message sent", dto));
    }

    @PostMapping(value = "/{conversationId}/attachments", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<ApiResponse<MessageDto>> uploadAttachment(
            @PathVariable Long conversationId,
            @RequestPart("file") MultipartFile file,
            @RequestParam(value = "caption", required = false) String caption,
            @RequestParam(value = "replyToMessageId", required = false) Long replyToMessageId,
            @AuthenticationPrincipal CustomUserDetails userDetails) throws IOException {
        MessageDto dto = conversationService.sendAttachment(conversationId, userDetails.getId(), file, caption, replyToMessageId);
        return ResponseEntity.ok(ApiResponse.ok("Attachment sent", dto));
    }

    @GetMapping("/attachments/{attachmentId}")
    public ResponseEntity<byte[]> downloadAttachment(
            @PathVariable Long attachmentId,
            @RequestParam(defaultValue = "false") boolean download,
            @AuthenticationPrincipal CustomUserDetails userDetails) {
        MessageAttachment att = conversationService.getAttachmentForUser(attachmentId, userDetails.getId());
        MediaType mediaType;
        try {
            mediaType = MediaType.parseMediaType(att.getContentType());
        } catch (Exception e) {
            mediaType = MediaType.APPLICATION_OCTET_STREAM;
        }
        String dispositionType = download ? "attachment" : "inline";
        String encodedName = URLEncoder.encode(att.getFileName(), StandardCharsets.UTF_8).replace("+", "%20");
        return ResponseEntity.ok()
                .contentType(mediaType)
                .header(HttpHeaders.CONTENT_DISPOSITION, dispositionType + "; filename*=UTF-8''" + encodedName)
                .header(HttpHeaders.CACHE_CONTROL, "private, max-age=86400")
                .body(att.getFileData());
    }

    @PutMapping("/{conversationId}/messages/{messageId}")
    public ResponseEntity<ApiResponse<MessageDto>> editMessage(
            @PathVariable Long conversationId,
            @PathVariable Long messageId,
            @Valid @RequestBody EditMessageRequest request,
            @AuthenticationPrincipal CustomUserDetails userDetails) {
        MessageDto dto = conversationService.editMessage(conversationId, messageId, userDetails.getId(), request.getContent());
        return ResponseEntity.ok(ApiResponse.ok("Message edited", dto));
    }

    @DeleteMapping("/{conversationId}/messages/{messageId}")
    public ResponseEntity<ApiResponse<MessageDto>> deleteMessage(
            @PathVariable Long conversationId,
            @PathVariable Long messageId,
            @RequestParam(defaultValue = "false") boolean forEveryone,
            @AuthenticationPrincipal CustomUserDetails userDetails) {
        MessageDto dto = conversationService.deleteMessage(conversationId, messageId, userDetails.getId(), forEveryone);
        return ResponseEntity.ok(ApiResponse.ok(forEveryone ? "Deleted for everyone" : "Deleted for me", dto));
    }

    @PostMapping("/{conversationId}/messages/{messageId}/reactions")
    public ResponseEntity<ApiResponse<MessageDto>> toggleReaction(
            @PathVariable Long conversationId,
            @PathVariable Long messageId,
            @Valid @RequestBody ReactionRequest request,
            @AuthenticationPrincipal CustomUserDetails userDetails) {
        MessageDto dto = conversationService.toggleReaction(conversationId, messageId, userDetails.getId(), request.getEmoji());
        return ResponseEntity.ok(ApiResponse.ok("Reaction updated", dto));
    }

    @DeleteMapping("/{conversationId}/messages/{messageId}/reactions")
    public ResponseEntity<ApiResponse<MessageDto>> removeReaction(
            @PathVariable Long conversationId,
            @PathVariable Long messageId,
            @AuthenticationPrincipal CustomUserDetails userDetails) {
        MessageDto dto = conversationService.removeReaction(conversationId, messageId, userDetails.getId());
        return ResponseEntity.ok(ApiResponse.ok("Reaction removed", dto));
    }

    @PostMapping("/{conversationId}/read")
    public ResponseEntity<ApiResponse<Void>> markAsRead(
            @PathVariable Long conversationId,
            @AuthenticationPrincipal CustomUserDetails userDetails) {
        conversationService.markAsRead(conversationId, userDetails.getId());
        return ResponseEntity.ok(ApiResponse.ok("Marked as read", null));
    }

    // --- STOMP WebSocket Handlers ---

    @MessageMapping("/chat/{conversationId}/send")
    public void sendMessageStomp(
            @DestinationVariable Long conversationId,
            @Payload SendMessageRequest request,
            Principal principal) {
        if (principal == null) {
            throw new IllegalArgumentException("Unauthenticated WebSocket session");
        }
        Long userId = Long.valueOf(principal.getName());
        conversationService.sendMessage(conversationId, userId, request);
    }

    @MessageMapping("/chat/{conversationId}/read")
    public void markAsReadStomp(
            @DestinationVariable Long conversationId,
            Principal principal) {
        if (principal == null) return;
        Long userId = Long.valueOf(principal.getName());
        conversationService.markAsRead(conversationId, userId);
    }
}
