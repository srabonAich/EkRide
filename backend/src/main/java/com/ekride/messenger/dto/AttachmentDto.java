package com.ekride.messenger.dto;

public class AttachmentDto {
    private Long id;
    private String name;
    private String type;
    private Long size;
    private String url;

    public AttachmentDto() {}

    public AttachmentDto(Long id, String name, String type, Long size, String url) {
        this.id = id;
        this.name = name;
        this.type = type;
        this.size = size;
        this.url = url;
    }

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }

    public String getName() { return name; }
    public void setName(String name) { this.name = name; }

    public String getType() { return type; }
    public void setType(String type) { this.type = type; }

    public Long getSize() { return size; }
    public void setSize(Long size) { this.size = size; }

    public String getUrl() { return url; }
    public void setUrl(String url) { this.url = url; }
}
