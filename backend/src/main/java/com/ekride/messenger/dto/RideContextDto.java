package com.ekride.messenger.dto;

import com.ekride.rides.Ride;
import com.ekride.rides.RideStatus;

import java.math.BigDecimal;

public class RideContextDto {
    private Long rideId;
    private String originAddress;
    private String destinationAddress;
    private Integer totalSeats;
    private Integer availableSeats;
    private Integer occupiedSeats;
    private RideStatus rideStatus;
    private String vehicleType; // "BIKE", "CNG", "CAR", "SUV_MPV"
    private BigDecimal estimatedTotalFare;

    public RideContextDto() {}

    public static RideContextDto fromRide(Ride ride) {
        RideContextDto dto = new RideContextDto();
        dto.setRideId(ride.getId());
        dto.setOriginAddress(ride.getOriginAddress());
        dto.setDestinationAddress(ride.getDestinationAddress());
        dto.setTotalSeats(ride.getTotalSeats());
        dto.setAvailableSeats(ride.getAvailableSeats());
        int total = ride.getTotalSeats() != null ? ride.getTotalSeats() : 4;
        int avail = ride.getAvailableSeats() != null ? ride.getAvailableSeats() : 0;
        dto.setOccupiedSeats(Math.max(1, total - avail));
        dto.setRideStatus(ride.getStatus());
        dto.setEstimatedTotalFare(ride.getEstimatedTotalFare());

        if (total <= 2) {
            dto.setVehicleType("BIKE");
        } else if (total == 3) {
            dto.setVehicleType("CNG");
        } else if (total <= 4) {
            dto.setVehicleType("CAR");
        } else {
            dto.setVehicleType("MPV"); // 5-6 seats
        }
        return dto;
    }

    public Long getRideId() { return rideId; }
    public void setRideId(Long rideId) { this.rideId = rideId; }

    public String getOriginAddress() { return originAddress; }
    public void setOriginAddress(String originAddress) { this.originAddress = originAddress; }

    public String getDestinationAddress() { return destinationAddress; }
    public void setDestinationAddress(String destinationAddress) { this.destinationAddress = destinationAddress; }

    public Integer getTotalSeats() { return totalSeats; }
    public void setTotalSeats(Integer totalSeats) { this.totalSeats = totalSeats; }

    public Integer getAvailableSeats() { return availableSeats; }
    public void setAvailableSeats(Integer availableSeats) { this.availableSeats = availableSeats; }

    public Integer getOccupiedSeats() { return occupiedSeats; }
    public void setOccupiedSeats(Integer occupiedSeats) { this.occupiedSeats = occupiedSeats; }

    public RideStatus getRideStatus() { return rideStatus; }
    public void setRideStatus(RideStatus rideStatus) { this.rideStatus = rideStatus; }

    public String getVehicleType() { return vehicleType; }
    public void setVehicleType(String vehicleType) { this.vehicleType = vehicleType; }

    public BigDecimal getEstimatedTotalFare() { return estimatedTotalFare; }
    public void setEstimatedTotalFare(BigDecimal estimatedTotalFare) { this.estimatedTotalFare = estimatedTotalFare; }
}
