import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:ekride_frontend/models/user.dart';
import 'package:ekride_frontend/services/api_service.dart';
import 'package:ekride_frontend/services/token_storage.dart';

class AuthProvider extends ChangeNotifier {
  final ApiService apiService;
  final TokenStorage _tokenStorage;

  User? _currentUser;
  String? _token;
  bool _isLoading = false;
  bool _isInitializing = false;
  String? _errorMessage;
  String? _infoMessage;
  String? _pendingVerificationEmail;
  int _pendingInitialCooldownSeconds = 0;
  String? _unverifiedLoginEmail;
  int? _lastErrorStatusCode;
  bool _isForgotPasswordOpen = false;
  String? _forgotPasswordInitialEmail;
  String? _prefilledLoginEmail;

  AuthProvider(this.apiService, {TokenStorage? tokenStorage})
      : _tokenStorage = tokenStorage ?? TokenStorage();

  User? get currentUser => _currentUser;
  String? get token => _token;
  bool get isLoading => _isLoading;
  bool get isInitializing => _isInitializing;
  String? get errorMessage => _errorMessage;
  String? get infoMessage => _infoMessage;
  String? get pendingVerificationEmail => _pendingVerificationEmail;
  int get pendingInitialCooldownSeconds => _pendingInitialCooldownSeconds;
  String? get unverifiedLoginEmail => _unverifiedLoginEmail;
  bool get requiresEmailVerification => _unverifiedLoginEmail != null;
  int? get lastErrorStatusCode => _lastErrorStatusCode;
  bool get isForgotPasswordOpen => _isForgotPasswordOpen;
  String? get forgotPasswordInitialEmail => _forgotPasswordInitialEmail;
  String? get prefilledLoginEmail => _prefilledLoginEmail;
  bool get isAuthenticated => _token != null && _currentUser != null;

  String? consumePrefilledLoginEmail() {
    final value = _prefilledLoginEmail;
    _prefilledLoginEmail = null;
    return value;
  }

  void openForgotPassword([String? initialEmail]) {
    _isForgotPasswordOpen = true;
    final trimmed = initialEmail?.trim();
    _forgotPasswordInitialEmail =
        (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
    _errorMessage = null;
    _infoMessage = null;
    _unverifiedLoginEmail = null;
    _lastErrorStatusCode = null;
    notifyListeners();
  }

  void closeForgotPassword() {
    _isForgotPasswordOpen = false;
    _forgotPasswordInitialEmail = null;
    _errorMessage = null;
    _infoMessage = null;
    _unverifiedLoginEmail = null;
    _lastErrorStatusCode = null;
    notifyListeners();
  }

  void clearError() {
    if (_errorMessage != null ||
        _infoMessage != null ||
        _unverifiedLoginEmail != null ||
        _lastErrorStatusCode != null) {
      _errorMessage = null;
      _infoMessage = null;
      _unverifiedLoginEmail = null;
      _lastErrorStatusCode = null;
      notifyListeners();
    }
  }

  void setValidationError(String message) {
    _errorMessage = message;
    _infoMessage = null;
    _unverifiedLoginEmail = null;
    _lastErrorStatusCode = null;
    notifyListeners();
  }

  void openVerificationForEmail(
    String email, {
    int initialCooldownSeconds = 0,
  }) {
    _pendingVerificationEmail = email.trim().toLowerCase();
    _pendingInitialCooldownSeconds = initialCooldownSeconds;
    _errorMessage = null;
    _infoMessage = null;
    _unverifiedLoginEmail = null;
    _lastErrorStatusCode = null;
    notifyListeners();
  }

  void clearPendingVerification() {
    _pendingVerificationEmail = null;
    _pendingInitialCooldownSeconds = 0;
    _errorMessage = null;
    _infoMessage = null;
    _unverifiedLoginEmail = null;
    _lastErrorStatusCode = null;
    notifyListeners();
  }

  /// Restores a previously saved JWT token on app startup / browser refresh
  /// by validating it against GET /api/v1/users/me.
  Future<void> restoreSession() async {
    final savedToken = _tokenStorage.readToken();
    if (savedToken == null || savedToken.isEmpty) {
      _isInitializing = false;
      return;
    }

    _isInitializing = true;
    _token = savedToken;
    apiService.setToken(savedToken);
    notifyListeners();

    try {
      final user = await apiService.getProfile();
      _currentUser = user;
      _errorMessage = null;
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403 || e.statusCode == 404) {
        _clearAuthState();
      } else {
        _token = null;
        _currentUser = null;
        apiService.setToken(null);
        _errorMessage = e.message;
      }
    } catch (_) {
      _clearAuthState();
    } finally {
      _isInitializing = false;
      notifyListeners();
    }
  }

  Future<bool> login(String email, String password) async {
    if (_isLoading) return false;
    _isLoading = true;
    _errorMessage = null;
    _infoMessage = null;
    _unverifiedLoginEmail = null;
    _lastErrorStatusCode = null;
    notifyListeners();

    try {
      final res = await apiService.login(email, password);
      final receivedToken = res['token'] as String?;
      if (receivedToken == null || receivedToken.isEmpty) {
        throw ApiException('Server did not return an authentication token.');
      }
      _token = receivedToken;
      apiService.setToken(receivedToken);
      _tokenStorage.writeToken(receivedToken);
      _currentUser = User.fromJson(res);
      _pendingVerificationEmail = null;
      _pendingInitialCooldownSeconds = 0;
      _isForgotPasswordOpen = false;
      _forgotPasswordInitialEmail = null;
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _lastErrorStatusCode = e.statusCode;
      if (e.statusCode == 403) {
        _unverifiedLoginEmail = email.trim().toLowerCase();
      }
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> register({
    required String email,
    required String password,
    required String fullName,
    String? phone,
    String? university,
    String? studentId,
    String role = 'PASSENGER',
  }) async {
    if (_isLoading) return false;
    _isLoading = true;
    _errorMessage = null;
    _infoMessage = null;
    _unverifiedLoginEmail = null;
    _lastErrorStatusCode = null;
    notifyListeners();

    try {
      final res = await apiService.register(
        email: email,
        password: password,
        fullName: fullName,
        phone: phone,
        university: university,
        studentId: studentId,
        role: role,
      );
      final registeredEmail =
          ((res['email'] as String?) ?? email).trim().toLowerCase();
      _clearAuthState();
      _pendingVerificationEmail = registeredEmail;
      _pendingInitialCooldownSeconds = 60;
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _lastErrorStatusCode = e.statusCode;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> verifyEmail(String email, String otp) async {
    if (_isLoading) return false;
    _isLoading = true;
    _errorMessage = null;
    _infoMessage = null;
    _lastErrorStatusCode = null;
    notifyListeners();

    try {
      final res = await apiService.verifyEmail(email: email, otp: otp);
      final receivedToken = res['token'] as String?;
      if (receivedToken == null || receivedToken.isEmpty) {
        throw ApiException('Server did not return an authentication token.');
      }
      _token = receivedToken;
      apiService.setToken(receivedToken);
      _tokenStorage.writeToken(receivedToken);
      _currentUser = User.fromJson(res);
      _pendingVerificationEmail = null;
      _pendingInitialCooldownSeconds = 0;
      _unverifiedLoginEmail = null;
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _lastErrorStatusCode = e.statusCode;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> resendOtp(String email) async {
    if (_isLoading) return false;
    _isLoading = true;
    _errorMessage = null;
    _infoMessage = null;
    _lastErrorStatusCode = null;
    notifyListeners();

    try {
      final message = await apiService.resendOtp(email: email);
      _infoMessage = message;
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _lastErrorStatusCode = e.statusCode;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> requestPasswordReset(String email) async {
    if (_isLoading) return false;
    _isLoading = true;
    _errorMessage = null;
    _infoMessage = null;
    _lastErrorStatusCode = null;
    notifyListeners();

    try {
      final message = await apiService.forgotPassword(email: email);
      _infoMessage = message;
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _lastErrorStatusCode = e.statusCode;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    if (_isLoading) return false;
    _isLoading = true;
    _errorMessage = null;
    _infoMessage = null;
    _lastErrorStatusCode = null;
    notifyListeners();

    try {
      final message = await apiService.resetPassword(
        email: email,
        otp: otp,
        newPassword: newPassword,
      );
      _clearAuthState();
      _isForgotPasswordOpen = false;
      _forgotPasswordInitialEmail = null;
      _prefilledLoginEmail = email.trim().toLowerCase();
      _infoMessage = message;
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _lastErrorStatusCode = e.statusCode;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> refreshProfile() async {
    if (_token == null || _token!.isEmpty) return false;
    try {
      final user = await apiService.getProfile();
      _currentUser = user;
      _errorMessage = null;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        _clearAuthState();
        _errorMessage = 'Session expired. Please sign in again.';
      } else {
        _errorMessage = e.message;
      }
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> _runAuthenticatedUserAction(Future<User> Function() action) async {
    if (_isLoading) return false;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _currentUser = await action();
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        _clearAuthState();
        _errorMessage = 'Session expired. Please sign in again.';
      } else {
        _errorMessage = e.message;
      }
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateProfile({
    required String fullName,
    String? phone,
    String? university,
    String? studentId,
    String? gender,
    String? bio,
    String? emergencyContact,
  }) {
    return _runAuthenticatedUserAction(
      () => apiService.updateProfile(
        fullName: fullName,
        phone: phone,
        university: university,
        studentId: studentId,
        gender: gender,
        bio: bio,
        emergencyContact: emergencyContact,
      ),
    );
  }

  Future<bool> uploadProfilePhoto({
    required Uint8List bytes,
    required String filename,
  }) {
    return _runAuthenticatedUserAction(
      () => apiService.uploadProfilePhoto(bytes: bytes, filename: filename),
    );
  }

  Future<bool> deleteProfilePhoto() {
    return _runAuthenticatedUserAction(() => apiService.deleteProfilePhoto());
  }

  Future<void> switchRole(String newRole) async {
    await _runAuthenticatedUserAction(() => apiService.switchRole(newRole));
  }

  void logout() {
    _clearAuthState();
    _errorMessage = null;
    _infoMessage = null;
    _pendingVerificationEmail = null;
    _pendingInitialCooldownSeconds = 0;
    _unverifiedLoginEmail = null;
    _lastErrorStatusCode = null;
    _isForgotPasswordOpen = false;
    _forgotPasswordInitialEmail = null;
    _prefilledLoginEmail = null;
    notifyListeners();
  }

  void _clearAuthState() {
    _currentUser = null;
    _token = null;
    apiService.setToken(null);
    _tokenStorage.clearToken();
  }
}
