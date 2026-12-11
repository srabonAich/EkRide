import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:ekride_frontend/models/user.dart';
import 'package:ekride_frontend/models/place.dart';
import 'package:ekride_frontend/models/candidate.dart';
import 'package:ekride_frontend/models/route_option.dart';
import 'package:ekride_frontend/models/booking.dart';
import 'package:ekride_frontend/models/chat_message.dart';
import 'package:ekride_frontend/models/conversation.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ApiService {
  static const String baseUrl = 'http://localhost:8080/api/v1';
  static const Duration _requestTimeout = Duration(seconds: 12);

  static String get originUrl => Uri.parse(baseUrl).origin;

  static String? resolveMediaUrl(String? path) {
    if (path == null || path.trim().isEmpty) return null;
    final trimmed = path.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return trimmed.startsWith('/') ? '$originUrl$trimmed' : '$originUrl/$trimmed';
  }

  final http.Client? _httpClient;

  ApiService({http.Client? httpClient}) : _httpClient = httpClient;

  String? _token;

  void setToken(String? token) {
    _token = token;
  }

  String? get token => _token;

  Future<http.Response> _post(
    Uri uri, {
    Map<String, String>? headers,
    Object? body,
  }) {
    if (_httpClient != null) {
      return _httpClient.post(uri, headers: headers, body: body);
    }
    return http.post(uri, headers: headers, body: body);
  }

  Map<String, String> get _headers {
    final map = {'Content-Type': 'application/json'};
    if (_token != null && _token!.isNotEmpty) {
      map['Authorization'] = 'Bearer $_token';
    }
    return map;
  }

  Map<String, dynamic> _decodeJsonObject(http.Response response) {
    if (response.body.isEmpty) {
      return {};
    }
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } catch (_) {
      // Handled below via status-aware fallback message.
    }
    throw ApiException(
      'Unexpected server response (HTTP ${response.statusCode}).',
      statusCode: response.statusCode,
    );
  }

  String _extractErrorMessage(
    http.Response response,
    Map<String, dynamic> data,
    String fallback,
  ) {
    final msg = data['message'];
    if (msg is String && msg.trim().isNotEmpty) {
      return msg.trim();
    }
    final nested = data['data'];
    if (nested is Map && nested.isNotEmpty) {
      final first = nested.values.first;
      if (first is String && first.trim().isNotEmpty) {
        return first.trim();
      }
    }
    if (response.statusCode == 401) {
      return 'Invalid credentials or expired session.';
    }
    if (response.statusCode >= 500) {
      return 'Server error (HTTP ${response.statusCode}). Please try again.';
    }
    return fallback;
  }

  Future<http.Response> _perform(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(_requestTimeout);
    } on TimeoutException {
      throw ApiException('Connection timed out. Please check that the backend is running.');
    } on http.ClientException {
      throw ApiException('Cannot reach the EkRide backend server on localhost:8080.');
    }
  }

  Future<Map<String, dynamic>> login(String email, String password) async {
    final response = await _perform(
      () => http.post(
        Uri.parse('$baseUrl/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email.trim(), 'password': password}),
      ),
    );
    final data = _decodeJsonObject(response);
    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        data['success'] == true &&
        data['data'] is Map<String, dynamic>) {
      return data['data'] as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, data, 'Login failed'),
      statusCode: response.statusCode,
    );
  }

  Future<Map<String, dynamic>> register({
    required String email,
    required String password,
    required String fullName,
    String? phone,
    String? university,
    String? studentId,
    String role = 'PASSENGER',
  }) async {
    final payload = <String, dynamic>{
      'email': email.trim(),
      'password': password,
      'fullName': fullName.trim(),
      'role': role,
    };
    if (phone != null && phone.trim().isNotEmpty) {
      payload['phone'] = phone.trim();
    }
    if (university != null && university.trim().isNotEmpty) {
      payload['university'] = university.trim();
    }
    if (studentId != null && studentId.trim().isNotEmpty) {
      payload['studentId'] = studentId.trim();
    }

    final response = await _perform(
      () => _post(
        Uri.parse('$baseUrl/auth/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      ),
    );
    final data = _decodeJsonObject(response);
    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        data['success'] == true &&
        data['data'] is Map<String, dynamic>) {
      return data['data'] as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, data, 'Registration failed'),
      statusCode: response.statusCode,
    );
  }

  Future<Map<String, dynamic>> verifyEmail({
    required String email,
    required String otp,
  }) async {
    final response = await _perform(
      () => _post(
        Uri.parse('$baseUrl/auth/verify-email'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email.trim(),
          'otp': otp.trim(),
        }),
      ),
    );
    final data = _decodeJsonObject(response);
    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        data['success'] == true &&
        data['data'] is Map<String, dynamic>) {
      return data['data'] as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, data, 'Email verification failed'),
      statusCode: response.statusCode,
    );
  }

  Future<String> resendOtp({required String email}) async {
    final response = await _perform(
      () => _post(
        Uri.parse('$baseUrl/auth/resend-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email.trim()}),
      ),
    );
    final data = _decodeJsonObject(response);
    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        data['success'] == true) {
      final msg = data['message'];
      if (msg is String && msg.trim().isNotEmpty) {
        return msg.trim();
      }
      return 'A new verification OTP has been sent to your university email.';
    }
    throw ApiException(
      _extractErrorMessage(response, data, 'Failed to resend OTP'),
      statusCode: response.statusCode,
    );
  }

  Future<String> forgotPassword({required String email}) async {
    final response = await _perform(
      () => _post(
        Uri.parse('$baseUrl/auth/forgot-password'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email.trim()}),
      ),
    );
    final data = _decodeJsonObject(response);
    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        data['success'] == true) {
      final msg = data['message'];
      if (msg is String && msg.trim().isNotEmpty) {
        return msg.trim();
      }
      return 'If an account exists for this email, a password reset code has been sent.';
    }
    throw ApiException(
      _extractErrorMessage(response, data, 'Failed to request password reset'),
      statusCode: response.statusCode,
    );
  }

  Future<String> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    final response = await _perform(
      () => _post(
        Uri.parse('$baseUrl/auth/reset-password'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email.trim(),
          'otp': otp.trim(),
          'newPassword': newPassword,
        }),
      ),
    );
    final data = _decodeJsonObject(response);
    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        data['success'] == true) {
      final msg = data['message'];
      if (msg is String && msg.trim().isNotEmpty) {
        return msg.trim();
      }
      return 'Password reset successfully. You can now sign in with your new password.';
    }
    throw ApiException(
      _extractErrorMessage(response, data, 'Failed to reset password'),
      statusCode: response.statusCode,
    );
  }

  Future<User> getProfile() async {
    final response = await _perform(
      () => http.get(Uri.parse('$baseUrl/users/me'), headers: _headers),
    );
    final data = _decodeJsonObject(response);
    if (response.statusCode == 200 &&
        data['success'] == true &&
        data['data'] is Map<String, dynamic>) {
      return User.fromJson(data['data'] as Map<String, dynamic>);
    }
    throw ApiException(
      _extractErrorMessage(response, data, 'Failed to load profile'),
      statusCode: response.statusCode,
    );
  }

  Future<User> updateProfile({
    required String fullName,
    String? phone,
    String? university,
    String? studentId,
    String? gender,
    String? bio,
    String? emergencyContact,
  }) async {
    final payload = <String, dynamic>{
      'fullName': fullName.trim(),
    };
    if (phone != null) payload['phone'] = phone.trim();
    if (university != null) payload['university'] = university.trim();
    if (studentId != null) payload['studentId'] = studentId.trim();
    if (gender != null) payload['gender'] = gender.trim();
    if (bio != null) payload['bio'] = bio.trim();
    if (emergencyContact != null) {
      payload['emergencyContact'] = emergencyContact.trim();
    }

    final response = await _perform(
      () => http.put(
        Uri.parse('$baseUrl/users/me'),
        headers: _headers,
        body: jsonEncode(payload),
      ),
    );
    final data = _decodeJsonObject(response);
    if (response.statusCode == 200 &&
        data['success'] == true &&
        data['data'] is Map<String, dynamic>) {
      return User.fromJson(data['data'] as Map<String, dynamic>);
    }
    throw ApiException(
      _extractErrorMessage(response, data, 'Failed to update profile'),
      statusCode: response.statusCode,
    );
  }

  Future<User> uploadProfilePhoto({
    required Uint8List bytes,
    required String filename,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/users/me/photo'),
    );
    if (_token != null && _token!.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $_token';
    }
    request.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    );

    final response = await _perform(
      () async => http.Response.fromStream(await request.send()),
    );
    final data = _decodeJsonObject(response);
    if (response.statusCode == 200 &&
        data['success'] == true &&
        data['data'] is Map<String, dynamic>) {
      return User.fromJson(data['data'] as Map<String, dynamic>);
    }
    throw ApiException(
      _extractErrorMessage(response, data, 'Failed to upload profile photo'),
      statusCode: response.statusCode,
    );
  }

  Future<User> deleteProfilePhoto() async {
    final response = await _perform(
      () => http.delete(Uri.parse('$baseUrl/users/me/photo'), headers: _headers),
    );
    final data = _decodeJsonObject(response);
    if (response.statusCode == 200 &&
        data['success'] == true &&
        data['data'] is Map<String, dynamic>) {
      return User.fromJson(data['data'] as Map<String, dynamic>);
    }
    throw ApiException(
      _extractErrorMessage(response, data, 'Failed to remove profile photo'),
      statusCode: response.statusCode,
    );
  }

  Future<User> switchRole(String newRole) async {
    final response = await _perform(
      () => http.post(
        Uri.parse('$baseUrl/users/switch-role'),
        headers: _headers,
        body: jsonEncode({'role': newRole}),
      ),
    );
    final data = _decodeJsonObject(response);
    if (response.statusCode == 200 &&
        data['success'] == true &&
        data['data'] is Map<String, dynamic>) {
      return User.fromJson(data['data'] as Map<String, dynamic>);
    }
    throw ApiException(
      _extractErrorMessage(response, data, 'Failed to switch role'),
      statusCode: response.statusCode,
    );
  }

  Future<List<PlacePrediction>> autocomplete(String query) async {
    final uri = Uri.parse('$baseUrl/routes/autocomplete?query=${Uri.encodeComponent(query)}');
    final response = await http.get(uri, headers: _headers);
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      if (data['success'] == true) {
        final list = data['data'] as List;
        return list.map((e) => PlacePrediction.fromJson(e)).toList();
      }
    }
    return [];
  }

  Future<PlacePrediction> getPlaceDetails(String placeId) async {
    final uri = Uri.parse('$baseUrl/routes/place-details?placeId=${Uri.encodeComponent(placeId)}');
    final response = await http.get(uri, headers: _headers);
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      if (data['success'] == true) {
        return PlacePrediction.fromJson(data['data']);
      }
    }
    throw Exception('Failed to get place details');
  }

  Future<List<CandidatePassenger>> getNearbyPassengers(double lat, double lng, {double? destLat, double? destLng, String? address}) async {
    var url = '$baseUrl/rides/nearby?lat=$lat&lng=$lng';
    if (destLat != null && destLng != null) {
      url += '&destLat=$destLat&destLng=$destLng';
    }
    if (address != null && address.isNotEmpty) {
      url += '&address=${Uri.encodeComponent(address)}';
    }
    final uri = Uri.parse(url);
    final response = await http.get(uri, headers: _headers);
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      if (data['success'] == true) {
        final list = data['data'] as List;
        return list.map((e) => CandidatePassenger.fromJson(e)).toList();
      }
    }
    return [];
  }

  Future<List<RouteOption>> getRouteOptions({
    required double originLat,
    required double originLng,
    required String originAddress,
    required double destLat,
    required double destLng,
    required String destAddress,
    int seats = 1,
  }) async {
    final uri = Uri.parse('$baseUrl/rides/options');
    final body = jsonEncode({
      'origin': {'lat': originLat, 'lng': originLng, 'address': originAddress},
      'destination': {'lat': destLat, 'lng': destLng, 'address': destAddress},
      'seatsRequired': seats,
    });
    final response = await http.post(uri, headers: _headers, body: body);
    final data = jsonDecode(response.body);
    if (response.statusCode == 200 && data['success'] == true) {
      final list = data['data'] as List;
      return list.map((e) => RouteOption.fromJson(e)).toList();
    }
    throw Exception(data['message'] ?? 'Failed to calculate options');
  }

  Future<RouteOption> getCustomPoolRoute({
    required double originLat,
    required double originLng,
    required String originAddress,
    required double destLat,
    required double destLng,
    required String destAddress,
    required List<int> selectedRideIds,
  }) async {
    final uri = Uri.parse('$baseUrl/rides/custom-pool');
    final body = jsonEncode({
      'origin': {'lat': originLat, 'lng': originLng, 'address': originAddress},
      'destination': {'lat': destLat, 'lng': destLng, 'address': destAddress},
      'selectedCandidateIds': selectedRideIds,
    });
    final response = await http.post(uri, headers: _headers, body: body);
    final data = jsonDecode(response.body);
    if (response.statusCode == 200 && data['success'] == true) {
      return RouteOption.fromJson(data['data']);
    }
    throw Exception(data['message'] ?? 'Failed to build custom pool');
  }

  Future<Booking> createBooking({
    required int rideId,
    required double pickupLat,
    required double pickupLng,
    required String pickupAddress,
    required double dropoffLat,
    required double dropoffLng,
    required String dropoffAddress,
    required int seats,
    required double individualFare,
    required double savings,
  }) async {
    final uri = Uri.parse('$baseUrl/bookings');
    final body = jsonEncode({
      'rideId': rideId,
      'pickup': {'lat': pickupLat, 'lng': pickupLng, 'address': pickupAddress},
      'dropoff': {'lat': dropoffLat, 'lng': dropoffLng, 'address': dropoffAddress},
      'seatsBooked': seats,
      'individualFare': individualFare,
      'savings': savings,
    });
    final response = await http.post(uri, headers: _headers, body: body);
    final data = jsonDecode(response.body);
    if (response.statusCode == 200 && data['success'] == true) {
      return Booking.fromJson(data['data']);
    }
    throw Exception(data['message'] ?? 'Booking failed');
  }

  Future<List<Booking>> getMyBookings() async {
    final response = await http.get(Uri.parse('$baseUrl/bookings/me'), headers: _headers);
    final data = jsonDecode(response.body);
    if (response.statusCode == 200 && data['success'] == true) {
      final list = data['data'] as List;
      return list.map((e) => Booking.fromJson(e)).toList();
    }
    return [];
  }

  Future<Booking> cancelBooking(int bookingId) async {
    final response = await http.post(Uri.parse('$baseUrl/bookings/$bookingId/cancel'), headers: _headers);
    final data = jsonDecode(response.body);
    if (response.statusCode == 200 && data['success'] == true) {
      return Booking.fromJson(data['data']);
    }
    throw Exception(data['message'] ?? 'Cancellation failed');
  }

  Future<void> updateLocation({
    required int rideId,
    required double lat,
    required double lng,
    double heading = 0.0,
    double speed = 5.0,
    bool isSimulated = true,
  }) async {
    final uri = Uri.parse('$baseUrl/location/update');
    final body = jsonEncode({
      'rideId': rideId,
      'lat': lat,
      'lng': lng,
      'heading': heading,
      'speed': speed,
      'isSimulated': isSimulated,
    });
    await http.post(uri, headers: _headers, body: body);
  }

  // --- In-App Messenger Endpoints ---

  Future<List<ConversationSummary>> getConversations() async {
    final response = await http.get(Uri.parse('$baseUrl/conversations'), headers: _headers);
    final data = jsonDecode(response.body);
    if (response.statusCode == 200 && data['success'] == true) {
      final list = data['data'] as List;
      return list.map((e) => ConversationSummary.fromJson(e)).toList();
    }
    return [];
  }

  Future<ConversationSummary> getConversationByRide(int rideId) async {
    final response = await http.get(Uri.parse('$baseUrl/conversations/by-ride/$rideId'), headers: _headers);
    final data = jsonDecode(response.body);
    if (response.statusCode == 200 && data['success'] == true) {
      return ConversationSummary.fromJson(data['data']);
    }
    throw Exception(data['message'] ?? 'Failed to load conversation for ride #$rideId');
  }

  Future<ConversationSummary> joinTestRide(int rideId) async {
    final response = await http.post(Uri.parse('$baseUrl/conversations/join-test-ride/$rideId'), headers: _headers);
    final data = jsonDecode(response.body);
    if (response.statusCode == 200 && data['success'] == true) {
      return ConversationSummary.fromJson(data['data']);
    }
    throw Exception(data['message'] ?? 'Failed to join test ride #$rideId');
  }

  Future<List<ChatMessage>> getMessages(int conversationId, {int page = 0, int size = 40}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/conversations/$conversationId/messages?page=$page&size=$size'),
      headers: _headers,
    );
    final data = jsonDecode(response.body);
    if (response.statusCode == 200 && data['success'] == true) {
      final list = data['data'] as List;
      return list.map((e) => ChatMessage.fromJson(e)).toList();
    }
    return [];
  }

  Future<ChatMessage> sendMessageRest(int conversationId, String content) async {
    final response = await http.post(
      Uri.parse('$baseUrl/conversations/$conversationId/messages'),
      headers: _headers,
      body: jsonEncode({'content': content}),
    );
    final data = jsonDecode(response.body);
    if (response.statusCode == 200 && data['success'] == true) {
      return ChatMessage.fromJson(data['data']);
    }
    throw Exception(data['message'] ?? 'Failed to send message');
  }

  Future<void> markAsRead(int conversationId) async {
    await http.post(
      Uri.parse('$baseUrl/conversations/$conversationId/read'),
      headers: _headers,
    );
  }
}
