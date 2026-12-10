package com.ekride.messenger.dto;

public class ReplyPreviewDto {
    private Long id;
    private String text;
    private String senderName;

    public ReplyPreviewDto() {}

    public ReplyPreviewDto(Long id, String text, String senderName) {
        this.id = id;
        this.text = text;
        this.senderName = senderName;
    }

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }

    public String getText() { return text; }
    public void setText(String text) { this.text = text; }

    public String getSenderName() { return senderName; }
    public void setSenderName(String senderName) { this.senderName = senderName; }
}
