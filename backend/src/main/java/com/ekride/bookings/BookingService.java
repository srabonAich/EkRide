package com.ekride.bookings;

import com.ekride.bookings.dto.BookingDto;
import com.ekride.bookings.dto.CreateBookingRequest;
import com.ekride.messenger.service.ConversationService;
import com.ekride.rides.*;
import com.ekride.users.User;
import com.ekride.users.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;

@Service
public class BookingService {
    private final BookingRepository bookingRepository;
    private final RideRepository rideRepository;
    private final RideStopRepository stopRepository;
    private final UserRepository userRepository;
    private final ConversationService conversationService;

    public BookingService(
            BookingRepository bookingRepository,
            RideRepository rideRepository,
            RideStopRepository stopRepository,
            UserRepository userRepository,
            ConversationService conversationService) {
        this.bookingRepository = bookingRepository;
        this.rideRepository = rideRepository;
        this.stopRepository = stopRepository;
        this.userRepository = userRepository;
        this.conversationService = conversationService;
    }

    @Transactional
    public BookingDto createBooking(Long passengerId, CreateBookingRequest request) {
        int seats = request.getSeatsBooked() != null ? request.getSeatsBooked() : 1;

        // When selectedPassengerIds is provided (or no existing rideId is given), create a dedicated ride & group chat
        // containing ONLY the booker and the specifically selected riders (2-6 total riders).
        if (request.getSelectedPassengerIds() != null || request.getRideId() == null) {
            Set<Long> uniquePeers = new LinkedHashSet<>();
            if (request.getSelectedPassengerIds() != null) {
                for (Long pid : request.getSelectedPassengerIds()) {
                    if (pid != null && !pid.equals(passengerId)) {
                        uniquePeers.add(pid);
                    }
                }
            }
            if (uniquePeers.size() > 5) {
                throw new IllegalArgumentException("A ride group supports at most 6 people (you + up to 5 selected peers)");
            }

            int requestedCapacity = request.getTotalSeats() != null ? request.getTotalSeats() : Math.max(2, uniquePeers.size() + 1);
            int totalSeats = Math.max(2, Math.min(6, Math.max(requestedCapacity, uniquePeers.size() + seats)));
            int remainingSeats = Math.max(0, totalSeats - seats - uniquePeers.size());

            Ride newRide = new Ride();
            newRide.setCreatorId(passengerId);
            newRide.setOriginLat(request.getPickup().getLat());
            newRide.setOriginLng(request.getPickup().getLng());
            newRide.setOriginAddress(request.getPickup().getAddress());
            newRide.setDestinationLat(request.getDropoff().getLat());
            newRide.setDestinationLng(request.getDropoff().getLng());
            newRide.setDestinationAddress(request.getDropoff().getAddress());
            newRide.setTotalSeats(totalSeats);
            newRide.setAvailableSeats(remainingSeats);
            newRide.setStatus(RideStatus.CONFIRMED);
            newRide.setEstimatedTotalFare(request.getEstimatedTotalFare() != null
                    ? request.getEstimatedTotalFare()
                    : (request.getIndividualFare() != null ? request.getIndividualFare() : BigDecimal.ZERO));
            newRide.setEstimatedDistanceMeters(request.getEstimatedDistanceMeters() != null ? request.getEstimatedDistanceMeters() : 0L);
            newRide.setEstimatedDurationSeconds(request.getEstimatedDurationSeconds() != null ? request.getEstimatedDurationSeconds() : 0L);
            newRide.setEncodedPolyline(request.getEncodedPolyline());
            newRide.setDepartureTime(Instant.now());

            Ride savedRide = rideRepository.save(newRide);

            Booking booking = new Booking();
            booking.setRideId(savedRide.getId());
            booking.setPassengerId(passengerId);
            booking.setSeatsBooked(seats);
            booking.setPickupLat(request.getPickup().getLat());
            booking.setPickupLng(request.getPickup().getLng());
            booking.setPickupAddress(request.getPickup().getAddress());
            booking.setDropoffLat(request.getDropoff().getLat());
            booking.setDropoffLng(request.getDropoff().getLng());
            booking.setDropoffAddress(request.getDropoff().getAddress());
            booking.setStatus(BookingStatus.CONFIRMED);
            booking.setIndividualFare(request.getIndividualFare() != null ? request.getIndividualFare() : BigDecimal.ZERO);
            booking.setSavings(request.getSavings() != null ? request.getSavings() : BigDecimal.ZERO);

            Booking savedBooking = bookingRepository.save(booking);

            RideStop originStop = new RideStop();
            originStop.setRideId(savedRide.getId());
            originStop.setPassengerId(passengerId);
            originStop.setStopOrder(1);
            originStop.setStopType(StopType.ORIGIN);
            originStop.setLat(booking.getPickupLat());
            originStop.setLng(booking.getPickupLng());
            originStop.setAddress(booking.getPickupAddress());
            stopRepository.save(originStop);

            RideStop destStop = new RideStop();
            destStop.setRideId(savedRide.getId());
            destStop.setPassengerId(passengerId);
            destStop.setStopOrder(2);
            destStop.setStopType(StopType.DESTINATION);
            destStop.setLat(booking.getDropoffLat());
            destStop.setLng(booking.getDropoffLng());
            destStop.setAddress(booking.getDropoffAddress());
            stopRepository.save(destStop);

            // Create GROUP conversation with ONLY the creator and the selected peers
            conversationService.createGroupConversationWithSelectedParticipants(
                    savedRide,
                    passengerId,
                    new ArrayList<>(uniquePeers),
                    request.getGroupTitle());

            User passenger = userRepository.findById(passengerId).orElse(null);
            return BookingDto.fromEntity(savedBooking, passenger != null ? passenger.getFullName() : "Passenger");
        }

        // Joining an existing specific Ride
        Ride ride = rideRepository.findByIdWithLock(request.getRideId())
                .orElseThrow(() -> new IllegalArgumentException("Ride not found: " + request.getRideId()));

        if (ride.getAvailableSeats() < seats) {
            throw new IllegalStateException("Not enough seats available! Requested: " + seats + ", Available: " + ride.getAvailableSeats());
        }

        if (ride.getStatus() == RideStatus.COMPLETED || ride.getStatus() == RideStatus.CANCELLED) {
            throw new IllegalStateException("Ride is no longer open for booking (status: " + ride.getStatus() + ")");
        }

        ride.setAvailableSeats(ride.getAvailableSeats() - seats);
        if (ride.getStatus() == RideStatus.REQUESTED) {
            ride.setStatus(RideStatus.CONFIRMED);
        }
        rideRepository.save(ride);

        Booking booking = new Booking();
        booking.setRideId(ride.getId());
        booking.setPassengerId(passengerId);
        booking.setSeatsBooked(seats);
        booking.setPickupLat(request.getPickup().getLat());
        booking.setPickupLng(request.getPickup().getLng());
        booking.setPickupAddress(request.getPickup().getAddress());
        booking.setDropoffLat(request.getDropoff().getLat());
        booking.setDropoffLng(request.getDropoff().getLng());
        booking.setDropoffAddress(request.getDropoff().getAddress());
        booking.setStatus(BookingStatus.CONFIRMED);
        booking.setIndividualFare(request.getIndividualFare() != null ? request.getIndividualFare() : BigDecimal.ZERO);
        booking.setSavings(request.getSavings() != null ? request.getSavings() : BigDecimal.ZERO);

        Booking savedBooking = bookingRepository.save(booking);

        List<RideStop> existingStops = stopRepository.findByRideIdOrderByStopOrderAsc(ride.getId());
        int nextOrder = existingStops.size() + 1;

        RideStop pickupStop = new RideStop();
        pickupStop.setRideId(ride.getId());
        pickupStop.setPassengerId(passengerId);
        pickupStop.setStopOrder(nextOrder++);
        pickupStop.setStopType(StopType.PICKUP);
        pickupStop.setLat(booking.getPickupLat());
        pickupStop.setLng(booking.getPickupLng());
        pickupStop.setAddress(booking.getPickupAddress());
        stopRepository.save(pickupStop);

        RideStop dropoffStop = new RideStop();
        dropoffStop.setRideId(ride.getId());
        dropoffStop.setPassengerId(passengerId);
        dropoffStop.setStopOrder(nextOrder);
        dropoffStop.setStopType(StopType.DROPOFF);
        dropoffStop.setLat(booking.getDropoffLat());
        dropoffStop.setLng(booking.getDropoffLng());
        dropoffStop.setAddress(booking.getDropoffAddress());
        stopRepository.save(dropoffStop);

        conversationService.addParticipantToRide(ride.getId(), passengerId);

        User passenger = userRepository.findById(passengerId).orElse(null);
        return BookingDto.fromEntity(savedBooking, passenger != null ? passenger.getFullName() : "Passenger");
    }

    public List<BookingDto> getBookingsForPassenger(Long passengerId) {
        List<Booking> list = bookingRepository.findByPassengerIdOrderByCreatedAtDesc(passengerId);
        User passenger = userRepository.findById(passengerId).orElse(null);
        String name = passenger != null ? passenger.getFullName() : "Passenger";

        List<BookingDto> dtos = new ArrayList<>();
        for (Booking b : list) {
            dtos.add(BookingDto.fromEntity(b, name));
        }
        return dtos;
    }

    @Transactional
    public BookingDto cancelBooking(Long bookingId, Long userId) {
        Booking booking = bookingRepository.findById(bookingId)
                .orElseThrow(() -> new IllegalArgumentException("Booking not found: " + bookingId));

        if (!booking.getPassengerId().equals(userId)) {
            throw new IllegalStateException("Only booking creator can cancel this booking");
        }

        if (booking.getStatus() == BookingStatus.CANCELLED) {
            return BookingDto.fromEntity(booking, "Passenger");
        }

        booking.setStatus(BookingStatus.CANCELLED);
        bookingRepository.save(booking);

        Ride ride = rideRepository.findByIdWithLock(booking.getRideId()).orElse(null);
        if (ride != null) {
            ride.setAvailableSeats(Math.min(ride.getTotalSeats(), ride.getAvailableSeats() + booking.getSeatsBooked()));
            rideRepository.save(ride);
        }

        conversationService.removeParticipantFromRide(booking.getRideId(), booking.getPassengerId());

        User passenger = userRepository.findById(userId).orElse(null);
        return BookingDto.fromEntity(booking, passenger != null ? passenger.getFullName() : "Passenger");
    }
}
