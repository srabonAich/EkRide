import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ekride_frontend/core/phone_validator.dart';
import 'package:ekride_frontend/models/user.dart';
import 'package:ekride_frontend/screens/profile_screen.dart';
import 'package:ekride_frontend/services/api_service.dart';
import 'package:ekride_frontend/services/app_settings_provider.dart';
import 'package:ekride_frontend/services/auth_provider.dart';
import 'package:ekride_frontend/services/avatar_picker.dart';
import 'package:ekride_frontend/services/token_storage.dart';

final Uint8List _minimalPng = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
]);

class _FakeTokenStorage implements TokenStorage {
  String? _token;
  _FakeTokenStorage([this._token]);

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

class _FakeAvatarPicker implements AvatarPicker {
  PickedImageFile? nextFile;

  @override
  Future<PickedImageFile?> pickImage() async => nextFile;
}

class _FakeApiService extends ApiService {
  User? profileToReturn;
  ApiException? profileError;
  Map<String, dynamic>? authResponseToReturn;
  ApiException? authError;
  User? updatedUserToReturn;
  ApiException? updateError;
  ApiException? photoError;
  String? uploadedPhotoUrl;

  @override
  Future<User> getProfile() async {
    if (profileError != null) throw profileError!;
    return profileToReturn!;
  }

  @override
  Future<User> updateProfile({
    required String fullName,
    String? phone,
    String? university,
    String? studentId,
    String? gender,
    String? bio,
    String? emergencyContact,
  }) async {
    if (updateError != null) throw updateError!;
    return updatedUserToReturn ??
        User(
          id: 1,
          email: 'student1@univ.edu',
          fullName: fullName,
          phone: phone?.isEmpty == true ? null : phone,
          university: university?.isEmpty == true ? null : university,
          studentId: studentId?.isEmpty == true ? null : studentId,
          gender: gender?.isEmpty == true ? null : gender,
          bio: bio?.isEmpty == true ? null : bio,
          emergencyContact:
              emergencyContact?.isEmpty == true ? null : emergencyContact,
          profilePhotoUrl: profileToReturn?.profilePhotoUrl,
          role: 'PASSENGER',
          rating: 4.95,
          createdAt: DateTime.utc(2026, 12, 1),
        );
  }

  @override
  Future<User> uploadProfilePhoto({
    required Uint8List bytes,
    required String filename,
  }) async {
    if (photoError != null) throw photoError!;
    uploadedPhotoUrl = '/uploads/avatars/test-uuid.png';
    return User(
      id: profileToReturn?.id ?? 1,
      email: profileToReturn?.email ?? 'student1@univ.edu',
      fullName: profileToReturn?.fullName ?? 'Abrar Rahman',
      profilePhotoUrl: uploadedPhotoUrl,
      role: profileToReturn?.role ?? 'PASSENGER',
      rating: profileToReturn?.rating ?? 4.95,
      createdAt: profileToReturn?.createdAt,
    );
  }

  @override
  Future<User> deleteProfilePhoto() async {
    if (photoError != null) throw photoError!;
    uploadedPhotoUrl = null;
    return User(
      id: profileToReturn?.id ?? 1,
      email: profileToReturn?.email ?? 'student1@univ.edu',
      fullName: profileToReturn?.fullName ?? 'Abrar Rahman',
      profilePhotoUrl: null,
      role: profileToReturn?.role ?? 'PASSENGER',
      rating: profileToReturn?.rating ?? 4.95,
      createdAt: profileToReturn?.createdAt,
    );
  }

  @override
  Future<Map<String, dynamic>> login(String email, String password) async {
    if (authError != null) throw authError!;
    return authResponseToReturn!;
  }

  @override
  Future<Map<String, dynamic>> register({
    required String email,
    required String password,
    required String fullName,
    String? phone,
    String? university,
    String? studentId,
    String role = 'PASSENGER',
  }) async {
    if (authError != null) throw authError!;
    return authResponseToReturn!;
  }
}

void main() {
  test('PhoneValidator enforces 11-digit Bangladesh mobile numbers', () {
    expect(PhoneValidator.validateOptionalBangladeshPhone(null), isNull);
    expect(PhoneValidator.validateOptionalBangladeshPhone('   '), isNull);
    expect(PhoneValidator.validateOptionalBangladeshPhone('01712345678'), isNull);
    expect(PhoneValidator.validateOptionalBangladeshPhone('+8801712345678'), isNull);
    expect(PhoneValidator.validateOptionalBangladeshPhone('8801812345678'), isNull);
    expect(PhoneValidator.validateOptionalBangladeshPhone('019 1234-5678'), isNull);

    expect(PhoneValidator.validateOptionalBangladeshPhone('0171234567'), isNotNull);   // 10 digits
    expect(PhoneValidator.validateOptionalBangladeshPhone('+880171234567'), isNotNull); // 10 digits intl
    expect(PhoneValidator.validateOptionalBangladeshPhone('017123456789'), isNotNull); // 12 digits
    expect(PhoneValidator.validateOptionalBangladeshPhone('01212345678'), isNotNull);  // invalid prefix
    expect(PhoneValidator.validateOptionalBangladeshPhone('+14155551234'), isNotNull);
  });

  test('AvatarFileValidator validates image signature and 2 MB limit', () {
    expect(AvatarFileValidator.validateImageBytes(_minimalPng), isNull);
    expect(AvatarFileValidator.validateImageBytes(Uint8List(0)), isNotNull);
    expect(
      AvatarFileValidator.validateImageBytes(Uint8List.fromList('<svg/>'.codeUnits)),
      isNotNull,
    );

    final oversized = Uint8List(AvatarFileValidator.maxAvatarBytes + 1);
    oversized.setRange(0, _minimalPng.length, _minimalPng);
    expect(AvatarFileValidator.validateImageBytes(oversized), isNotNull);
  });

  test('ApiService.resolveMediaUrl resolves relative avatar paths', () {
    expect(ApiService.resolveMediaUrl(null), isNull);
    expect(
      ApiService.resolveMediaUrl('/uploads/avatars/abc.png'),
      'http://localhost:8080/uploads/avatars/abc.png',
    );
    expect(
      ApiService.resolveMediaUrl('https://cdn.example.com/a.png'),
      'https://cdn.example.com/a.png',
    );
  });

  test('User.fromJson parses extended Step 2 & Step 5 profile fields', () {
    final user = User.fromJson({
      'id': 39,
      'email': 'alice@univ.edu',
      'fullName': 'Alice Rahman',
      'phone': '+8801711000099',
      'university': 'BUET',
      'studentId': 'BUET-21',
      'gender': 'Female',
      'bio': 'Daily commuter',
      'emergencyContact': '+8801811000000',
      'profilePhotoUrl': '/uploads/avatars/alice.png',
      'role': 'PASSENGER',
      'rating': 4.95,
      'createdAt': '2026-12-07T16:12:04Z',
    });

    expect(user.id, 39);
    expect(user.email, 'alice@univ.edu');
    expect(user.gender, 'Female');
    expect(user.bio, 'Daily commuter');
    expect(user.emergencyContact, '+8801811000000');
    expect(user.profilePhotoUrl, '/uploads/avatars/alice.png');
    expect(user.rating, 4.95);
    expect(user.createdAt, isNotNull);
  });

  test('restoreSession restores authenticated user when saved token is valid', () async {
    final storage = _FakeTokenStorage('saved-jwt-123');
    final api = _FakeApiService()
      ..profileToReturn = User(
        id: 1,
        email: 'student1@univ.edu',
        fullName: 'Abrar Rahman',
        role: 'PASSENGER',
        rating: 4.95,
      );

    final auth = AuthProvider(api, tokenStorage: storage);
    await auth.restoreSession();

    expect(auth.isInitializing, isFalse);
    expect(auth.isAuthenticated, isTrue);
    expect(auth.token, 'saved-jwt-123');
    expect(api.token, 'saved-jwt-123');
    expect(auth.currentUser?.email, 'student1@univ.edu');
  });

  test('restoreSession clears saved token when backend rejects with 401', () async {
    final storage = _FakeTokenStorage('expired-jwt');
    final api = _FakeApiService()
      ..profileError = ApiException('Authentication required', statusCode: 401);

    final auth = AuthProvider(api, tokenStorage: storage);
    await auth.restoreSession();

    expect(auth.isInitializing, isFalse);
    expect(auth.isAuthenticated, isFalse);
    expect(auth.token, isNull);
    expect(api.token, isNull);
    expect(storage.readToken(), isNull);
  });

  test('login stores token and logout clears token', () async {
    final storage = _FakeTokenStorage();
    final api = _FakeApiService()
      ..authResponseToReturn = {
        'token': 'fresh-jwt',
        'id': 7,
        'email': 'student7@univ.edu',
        'fullName': 'Student Seven',
        'role': 'DRIVER',
        'rating': 5.0,
      };

    final auth = AuthProvider(api, tokenStorage: storage);
    final ok = await auth.login('student7@univ.edu', 'pass1234');

    expect(ok, isTrue);
    expect(auth.isAuthenticated, isTrue);
    expect(storage.readToken(), 'fresh-jwt');
    expect(api.token, 'fresh-jwt');

    auth.logout();
    expect(auth.isAuthenticated, isFalse);
    expect(storage.readToken(), isNull);
    expect(api.token, isNull);
  });

  test('uploadProfilePhoto and deleteProfilePhoto sync user state and handle 401', () async {
    final storage = _FakeTokenStorage('jwt-photo');
    final api = _FakeApiService()
      ..profileToReturn = User(
        id: 1,
        email: 'student1@univ.edu',
        fullName: 'Abrar Rahman',
        role: 'PASSENGER',
        rating: 4.95,
      );

    final auth = AuthProvider(api, tokenStorage: storage);
    await auth.restoreSession();

    final uploaded = await auth.uploadProfilePhoto(
      bytes: _minimalPng,
      filename: 'avatar.png',
    );
    expect(uploaded, isTrue);
    expect(auth.currentUser?.profilePhotoUrl, '/uploads/avatars/test-uuid.png');

    final removed = await auth.deleteProfilePhoto();
    expect(removed, isTrue);
    expect(auth.currentUser?.profilePhotoUrl, isNull);

    api.photoError = ApiException('Authentication required', statusCode: 401);
    final expired = await auth.uploadProfilePhoto(
      bytes: _minimalPng,
      filename: 'avatar.png',
    );
    expect(expired, isFalse);
    expect(auth.isAuthenticated, isFalse);
    expect(storage.readToken(), isNull);
  });

  testWidgets('ProfileScreen enforces BD phone validation and photo upload/remove',
      (WidgetTester tester) async {
    final storage = _FakeTokenStorage('jwt-widget');
    final picker = _FakeAvatarPicker();
    final api = _FakeApiService()
      ..profileToReturn = User(
        id: 1,
        email: 'widget@univ.edu',
        fullName: 'Widget Student',
        role: 'PASSENGER',
        rating: 4.80,
        createdAt: DateTime.utc(2026, 12, 1),
      );

    final auth = AuthProvider(api, tokenStorage: storage);
    await auth.restoreSession();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppSettingsProvider()),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ],
        child: MaterialApp(home: ProfileScreen(avatarPicker: picker)),
      ),
    );
    await tester.pumpAndSettle();

    // Test invalid 10-digit BD phone blocked on frontend
    await tester.tap(find.text('Edit Profile'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), '0171234567');
    await tester.ensureVisible(find.text('Save Changes'));
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(find.text(PhoneValidator.invalidBdPhoneMessage), findsOneWidget);
    expect(find.text('0171234567'), findsOneWidget);

    await tester.ensureVisible(find.text('Cancel'));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Test invalid image bytes rejected on frontend
    picker.nextFile = PickedImageFile(
      name: 'bad.png',
      mimeType: 'image/png',
      bytes: Uint8List.fromList('not-an-image'.codeUnits),
    );
    await tester.ensureVisible(find.text('Upload Photo'));
    await tester.tap(find.text('Upload Photo'));
    await tester.pumpAndSettle();
    expect(find.text('Only JPEG, PNG, and WebP images are allowed.'), findsOneWidget);

    // Test valid PNG upload succeeds
    picker.nextFile = PickedImageFile(
      name: 'good.png',
      mimeType: 'image/png',
      bytes: _minimalPng,
    );
    await tester.tap(find.text('Upload Photo'));
    await tester.pumpAndSettle();
    expect(find.text('Profile photo updated.'), findsOneWidget);
    expect(find.text('Change Photo'), findsOneWidget);
    expect(find.text('Remove Photo'), findsOneWidget);
  });
}
