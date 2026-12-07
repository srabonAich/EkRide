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

  AuthProvider(this.apiService, {TokenStorage? tokenStorage})
      : _tokenStorage = tokenStorage ?? TokenStorage();

  User? get currentUser => _currentUser;
  String? get token => _token;
  bool get isLoading => _isLoading;
  bool get isInitializing => _isInitializing;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => _token != null && _currentUser != null;

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  void setValidationError(String message) {
    _errorMessage = message;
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
      _isLoading = false;
      notifyListeners();
      return true;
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
      final receivedToken = res['token'] as String?;
      if (receivedToken == null || receivedToken.isEmpty) {
        throw ApiException('Server did not return an authentication token.');
      }
      _token = receivedToken;
      apiService.setToken(receivedToken);
      _tokenStorage.writeToken(receivedToken);
      _currentUser = User.fromJson(res);
      _isLoading = false;
      notifyListeners();
      return true;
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
    notifyListeners();
  }

  void _clearAuthState() {
    _currentUser = null;
    _token = null;
    apiService.setToken(null);
    _tokenStorage.clearToken();
  }
}
