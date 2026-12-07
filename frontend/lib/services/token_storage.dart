import 'token_storage_stub.dart'
    if (dart.library.js_interop) 'token_storage_web.dart';

abstract class TokenStorage {
  factory TokenStorage() => createTokenStorage();

  String? readToken();
  void writeToken(String token);
  void clearToken();
}
