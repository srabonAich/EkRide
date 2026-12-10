package com.ekride.messenger.dto;

public class ReactionDto {
    private String emoji;
    private Long userId;
    private String userName;

    public ReactionDto() {}

    public ReactionDto(String emoji, Long userId, String userName) {
        this.emoji = emoji;
        this.userId = userId;
        this.userName = userName;
    }

    public String getEmoji() { return emoji; }
    public void setEmoji(String emoji) { this.emoji = emoji; }

    public Long getUserId() { return userId; }
    public void setUserId(Long userId) { this.userId = userId; }

    public String getUserName() { return userName; }
    public void setUserName(String userName) { this.userName = userName; }
}
