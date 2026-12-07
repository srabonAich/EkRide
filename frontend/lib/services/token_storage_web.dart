import 'dart:js_interop';
import 'token_storage.dart';

@JS('window.localStorage')
external _BrowserStorage? get _localStorage;

extension type _BrowserStorage(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
  external void removeItem(String key);
}

class _WebTokenStorage implements TokenStorage {
  static const String _tokenKey = 'ekride_jwt_token';

  @override
  String? readToken() {
    try {
      final token = _localStorage?.getItem(_tokenKey);
      if (token == null || token.trim().isEmpty) return null;
      return token;
    } catch (_) {
      return null;
    }
  }

  @override
  void writeToken(String token) {
    try {
      _localStorage?.setItem(_tokenKey, token);
    } catch (_) {
      // Ignore storage quota/privacy-mode errors cleanly.
    }
  }

  @override
  void clearToken() {
    try {
      _localStorage?.removeItem(_tokenKey);
    } catch (_) {
      // Ignore storage privacy-mode errors cleanly.
    }
  }
}

TokenStorage createTokenStorage() => _WebTokenStorage();
