import 'token_storage.dart';

class _MemoryTokenStorage implements TokenStorage {
  String? _token;

  @override
  String? readToken() => _token;

  @override
  void writeToken(String token) {
    _token = token;
  }

  @override
  void clearToken() {
    _token = null;
  }
}

TokenStorage createTokenStorage() => _MemoryTokenStorage();
