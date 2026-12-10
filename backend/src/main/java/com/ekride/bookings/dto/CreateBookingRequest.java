package com.ekride.bookings.dto;

import com.ekride.routes.dto.LocationDto;
import jakarta.validation.constraints.NotNull;
import java.math.BigDecimal;
import java.util.List;

public class CreateBookingRequest {
    private Long rideId;

    @NotNull(message = "Pickup location is required")
    private LocationDto pickup;

    @NotNull(message = "Dropoff location is required")
    private LocationDto dropoff;

    private Integer seatsBooked = 1;
    private BigDecimal individualFare;
    private BigDecimal savings;

    // For creating a dedicated ride + group chat with ONLY selected passengers (2-6 riders)
    private List<Long> selectedPassengerIds;
    private Integer totalSeats;
    private BigDecimal estimatedTotalFare;
    private Long estimatedDistanceMeters;
    private Long estimatedDurationSeconds;
    private String encodedPolyline;
    private String groupTitle;

    public Long getRideId() { return rideId; }
    public void setRideId(Long rideId) { this.rideId = rideId; }
    public LocationDto getPickup() { return pickup; }
    public void setPickup(LocationDto pickup) { this.pickup = pickup; }
    public LocationDto getDropoff() { return dropoff; }
    public void setDropoff(LocationDto dropoff) { this.dropoff = dropoff; }
    public Integer getSeatsBooked() { return seatsBooked; }
    public void setSeatsBooked(Integer seatsBooked) { this.seatsBooked = seatsBooked; }
    public BigDecimal getIndividualFare() { return individualFare; }
    public void setIndividualFare(BigDecimal individualFare) { this.individualFare = individualFare; }
    public BigDecimal getSavings() { return savings; }
    public void setSavings(BigDecimal savings) { this.savings = savings; }
    public List<Long> getSelectedPassengerIds() { return selectedPassengerIds; }
    public void setSelectedPassengerIds(List<Long> selectedPassengerIds) { this.selectedPassengerIds = selectedPassengerIds; }
    public Integer getTotalSeats() { return totalSeats; }
    public void setTotalSeats(Integer totalSeats) { this.totalSeats = totalSeats; }
    public BigDecimal getEstimatedTotalFare() { return estimatedTotalFare; }
    public void setEstimatedTotalFare(BigDecimal estimatedTotalFare) { this.estimatedTotalFare = estimatedTotalFare; }
    public Long getEstimatedDistanceMeters() { return estimatedDistanceMeters; }
    public void setEstimatedDistanceMeters(Long estimatedDistanceMeters) { this.estimatedDistanceMeters = estimatedDistanceMeters; }
    public Long getEstimatedDurationSeconds() { return estimatedDurationSeconds; }
    public void setEstimatedDurationSeconds(Long estimatedDurationSeconds) { this.estimatedDurationSeconds = estimatedDurationSeconds; }
    public String getEncodedPolyline() { return encodedPolyline; }
    public void setEncodedPolyline(String encodedPolyline) { this.encodedPolyline = encodedPolyline; }
    public String getGroupTitle() { return groupTitle; }
    public void setGroupTitle(String groupTitle) { this.groupTitle = groupTitle; }
}
