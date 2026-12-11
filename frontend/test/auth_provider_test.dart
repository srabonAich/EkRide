import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:ekride_frontend/core/phone_validator.dart';
import 'package:ekride_frontend/core/university_email_validator.dart';
import 'package:ekride_frontend/models/user.dart';
import 'package:ekride_frontend/screens/auth_screen.dart';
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
  Map<String, dynamic>? verifyResponseToReturn;
  ApiException? verifyError;
  String? resendMessageToReturn;
  ApiException? resendError;
  String? forgotMessageToReturn;
  ApiException? forgotError;
  String? resetMessageToReturn;
  ApiException? resetError;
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

  @override
  Future<Map<String, dynamic>> verifyEmail({
    required String email,
    required String otp,
  }) async {
    if (verifyError != null) throw verifyError!;
    return verifyResponseToReturn!;
  }

  @override
  Future<String> resendOtp({required String email}) async {
    if (resendError != null) throw resendError!;
    return resendMessageToReturn ??
        'A new verification OTP has been sent to your university email';
  }

  @override
  Future<String> forgotPassword({required String email}) async {
    if (forgotError != null) throw forgotError!;
    return forgotMessageToReturn ??
        'If an account exists for this email, a password reset code has been sent.';
  }

  @override
  Future<String> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    if (resetError != null) throw resetError!;
    return resetMessageToReturn ??
        'Password reset successfully. You can now sign in with your new password.';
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
    expect(find.text('Verified Email'), findsOneWidget);
  });

  test('UniversityEmailValidator allows Dhaka university domains and rejects spoofs', () {
    const allowed = [
      'student@du.ac.bd',
      'srabon@cs.du.ac.bd',
      'srabon-2022115890@cs.du.ac.bd',
      'USER@EEE.DU.AC.BD',
      'std@ug.buet.ac.bd',
      'std@g.bracu.ac.bd',
      'std@northsouth.edu',
      'std@bscse.uiu.ac.bd',
      'std@diu.edu.bd',
      'std@daffodilvarsity.edu.bd',
      'std@uap-bd.edu',
      'std@presidency.edu.bd',
    ];
    for (final email in allowed) {
      expect(
        UniversityEmailValidator.validateForSignUp(email),
        isNull,
        reason: 'Expected allowed: $email',
      );
    }

    const rejected = [
      'user@fakedu.ac.bd',
      'user@du.ac.bd.evil.com',
      'user@buet.ac.bd.evil.com',
      'user@notnorthsouth.edu',
      'user@gmail.com',
      'student@univ.edu',
      'user@.du.ac.bd',
      'user@foo..du.ac.bd',
    ];
    for (final email in rejected) {
      expect(
        UniversityEmailValidator.validateForSignUp(email),
        isNotNull,
        reason: 'Expected rejected: $email',
      );
    }
  });

  test('Register does not persist token; verifyEmail persists token and logs user in', () async {
    final storage = _FakeTokenStorage();
    final api = _FakeApiService()
      ..authResponseToReturn = {
        'token': null,
        'id': 42,
        'email': 'srabon-2022115890@cs.du.ac.bd',
        'fullName': 'Srabon DU',
        'role': 'PASSENGER',
        'rating': 5.0,
        'emailVerified': false,
      }
      ..verifyResponseToReturn = {
        'token': 'verified-jwt-42',
        'id': 42,
        'email': 'srabon-2022115890@cs.du.ac.bd',
        'fullName': 'Srabon DU',
        'role': 'PASSENGER',
        'rating': 5.0,
        'emailVerified': true,
      };

    final auth = AuthProvider(api, tokenStorage: storage);
    final registered = await auth.register(
      email: 'srabon-2022115890@cs.du.ac.bd',
      password: 'password123',
      fullName: 'Srabon DU',
    );

    expect(registered, isTrue);
    expect(auth.isAuthenticated, isFalse);
    expect(auth.token, isNull);
    expect(storage.readToken(), isNull);
    expect(api.token, isNull);
    expect(auth.pendingVerificationEmail, 'srabon-2022115890@cs.du.ac.bd');
    expect(auth.pendingInitialCooldownSeconds, 60);

    final verified = await auth.verifyEmail('srabon-2022115890@cs.du.ac.bd', '123456');
    expect(verified, isTrue);
    expect(auth.isAuthenticated, isTrue);
    expect(auth.token, 'verified-jwt-42');
    expect(storage.readToken(), 'verified-jwt-42');
    expect(auth.pendingVerificationEmail, isNull);
    expect(auth.currentUser?.emailVerified, isTrue);
  });

  test('Unverified 403 login signals verification needed and resendOtp handles success + 429', () async {
    final storage = _FakeTokenStorage();
    final api = _FakeApiService()
      ..authError = ApiException(
        'Please verify your university email before signing in',
        statusCode: 403,
      );

    final auth = AuthProvider(api, tokenStorage: storage);
    final loginOk = await auth.login('pending@cs.du.ac.bd', 'password123');

    expect(loginOk, isFalse);
    expect(auth.isAuthenticated, isFalse);
    expect(auth.requiresEmailVerification, isTrue);
    expect(auth.unverifiedLoginEmail, 'pending@cs.du.ac.bd');
    expect(auth.errorMessage, 'Please verify your university email before signing in');

    auth.openVerificationForEmail(auth.unverifiedLoginEmail!);
    expect(auth.pendingVerificationEmail, 'pending@cs.du.ac.bd');
    expect(auth.pendingInitialCooldownSeconds, 0);

    api.resendMessageToReturn = 'A new verification OTP has been sent to your university email';
    final resendOk = await auth.resendOtp('pending@cs.du.ac.bd');
    expect(resendOk, isTrue);
    expect(auth.infoMessage, 'A new verification OTP has been sent to your university email');

    api.resendError = ApiException(
      'Please wait 45 seconds before requesting a new OTP',
      statusCode: 429,
    );
    final rateLimited = await auth.resendOtp('pending@cs.du.ac.bd');
    expect(rateLimited, isFalse);
    expect(auth.lastErrorStatusCode, 429);
    expect(auth.errorMessage, 'Please wait 45 seconds before requesting a new OTP');
  });

  test('ApiService register, verifyEmail, and resendOtp handle HTTP contracts', () async {
    final mockClient = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/auth/register')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'Registration successful',
            'data': {
              'token': null,
              'id': 11,
              'email': 'std@du.ac.bd',
              'fullName': 'DU Student',
              'role': 'PASSENGER',
              'rating': 5.0,
              'emailVerified': false,
            },
          }),
          201,
        );
      }
      if (path.endsWith('/auth/verify-email')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'Email verified successfully',
            'data': {
              'token': 'jwt-abc',
              'id': 11,
              'email': 'std@du.ac.bd',
              'fullName': 'DU Student',
              'role': 'PASSENGER',
              'rating': 5.0,
              'emailVerified': true,
            },
          }),
          200,
        );
      }
      if (path.endsWith('/auth/resend-otp')) {
        return http.Response(
          jsonEncode({
            'success': false,
            'message': 'Please wait 52 seconds before requesting a new OTP',
            'data': null,
          }),
          429,
        );
      }
      return http.Response('{}', 404);
    });

    final api = ApiService(httpClient: mockClient);
    final reg = await api.register(
      email: 'std@du.ac.bd',
      password: 'password123',
      fullName: 'DU Student',
    );
    expect(reg['token'], isNull);
    expect(reg['emailVerified'], isFalse);

    final verified = await api.verifyEmail(email: 'std@du.ac.bd', otp: '123456');
    expect(verified['token'], 'jwt-abc');
    expect(verified['emailVerified'], isTrue);

    expect(
      () => api.resendOtp(email: 'std@du.ac.bd'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 429)
            .having((e) => e.message, 'message', contains('52 seconds')),
      ),
    );
  });

  testWidgets('AuthScreen validates DU email on Sign Up, navigates to OTP screen, and supports 403 Verify Email jump',
      (WidgetTester tester) async {
    final storage = _FakeTokenStorage();
    final api = _FakeApiService()
      ..authResponseToReturn = {
        'token': null,
        'id': 88,
        'email': 'student@g.bracu.ac.bd',
        'fullName': 'BRACU Student',
        'role': 'PASSENGER',
        'rating': 5.0,
        'emailVerified': false,
      }
      ..verifyResponseToReturn = {
        'token': 'jwt-88',
        'id': 88,
        'email': 'student@g.bracu.ac.bd',
        'fullName': 'BRACU Student',
        'role': 'PASSENGER',
        'rating': 5.0,
        'emailVerified': true,
      };

    final auth = AuthProvider(api, tokenStorage: storage);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppSettingsProvider()),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ],
        child: const MaterialApp(home: AuthScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Switch to Register tab
    await tester.tap(find.text('Register Account'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'CS Student');
    await tester.enterText(find.byType(TextField).at(1), 'student@gmail.com');
    await tester.enterText(find.byType(TextField).at(2), 'password123');
    await tester.ensureVisible(find.text('Create Student Account'));
    await tester.tap(find.text('Create Student Account'));
    await tester.pumpAndSettle();

    expect(
      find.text(UniversityEmailValidator.invalidDhakaUniversityEmailMessage),
      findsOneWidget,
    );
    expect(auth.pendingVerificationEmail, isNull);

    // Fix email to valid Dhaka university subdomain -> moves to OtpVerificationScreen
    await tester.enterText(find.byType(TextField).at(1), 'student@g.bracu.ac.bd');
    await tester.ensureVisible(find.text('Create Student Account'));
    await tester.tap(find.text('Create Student Account'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Verify University Email'), findsOneWidget);
    expect(find.text('student@g.bracu.ac.bd'), findsOneWidget);
    expect(find.text('Resend OTP (60s)'), findsOneWidget);

    // Back / Change Email returns to AuthScreen
    await tester.ensureVisible(find.text('Back / Change Email'));
    await tester.tap(find.text('Back / Change Email'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Verify University Email'), findsNothing);
    expect(auth.pendingVerificationEmail, isNull);

    // Switch to Sign In tab and simulate 403 unverified login
    await tester.ensureVisible(find.text('Sign In'));
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();
    api.authError = ApiException(
      'Please verify your university email before signing in',
      statusCode: 403,
    );
    await tester.enterText(find.byType(TextField).at(0), 'student@cs.du.ac.bd');
    await tester.enterText(find.byType(TextField).at(1), 'password123');
    await tester.ensureVisible(find.text('Sign In to Campus Network'));
    await tester.tap(find.text('Sign In to Campus Network'));
    await tester.pumpAndSettle();

    expect(find.text('Verify Email'), findsOneWidget);
    await tester.ensureVisible(find.text('Verify Email'));
    await tester.tap(find.text('Verify Email'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Verify University Email'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '123456');
    await tester.ensureVisible(find.text('Verify Email'));
    await tester.tap(find.text('Verify Email'));
    await tester.pumpAndSettle();

    expect(auth.isAuthenticated, isTrue);
    expect(auth.token, 'jwt-88');
  });

  test('requestPasswordReset handles 200 and 429; resetPassword handles 400 and 200 without saving JWT',
      () async {
    final storage = _FakeTokenStorage();
    final api = _FakeApiService();
    final auth = AuthProvider(api, tokenStorage: storage);

    final reqOk = await auth.requestPasswordReset('student1@univ.edu');
    expect(reqOk, isTrue);
    expect(
      auth.infoMessage,
      'If an account exists for this email, a password reset code has been sent.',
    );

    api.forgotError = ApiException(
      'Please wait 55 seconds before requesting a new OTP',
      statusCode: 429,
    );
    final reqRateLimited = await auth.requestPasswordReset('student1@univ.edu');
    expect(reqRateLimited, isFalse);
    expect(auth.lastErrorStatusCode, 429);
    expect(auth.errorMessage, 'Please wait 55 seconds before requesting a new OTP');

    api.resetError = ApiException(
      'Invalid verification OTP. 4 attempt(s) remaining.',
      statusCode: 400,
    );
    final wrongOtp = await auth.resetPassword(
      email: 'student1@univ.edu',
      otp: '000000',
      newPassword: 'newPassword123',
    );
    expect(wrongOtp, isFalse);
    expect(auth.lastErrorStatusCode, 400);
    expect(auth.errorMessage, 'Invalid verification OTP. 4 attempt(s) remaining.');
    expect(auth.isAuthenticated, isFalse);
    expect(storage.readToken(), isNull);

    api.resetError = null;
    final resetOk = await auth.resetPassword(
      email: 'student1@univ.edu',
      otp: '123456',
      newPassword: 'newPassword123',
    );
    expect(resetOk, isTrue);
    expect(auth.isAuthenticated, isFalse);
    expect(auth.token, isNull);
    expect(storage.readToken(), isNull);
    expect(auth.isForgotPasswordOpen, isFalse);
    expect(auth.prefilledLoginEmail, 'student1@univ.edu');
    expect(
      auth.infoMessage,
      'Password reset successfully. You can now sign in with your new password.',
    );
  });

  test('ApiService forgotPassword and resetPassword handle HTTP contracts', () async {
    final mockClient = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/auth/forgot-password')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['email'] == 'cooldown@univ.edu') {
          return http.Response(
            jsonEncode({
              'success': false,
              'message': 'Please wait 48 seconds before requesting a new OTP',
              'data': null,
            }),
            429,
          );
        }
        return http.Response(
          jsonEncode({
            'success': true,
            'message':
                'If an account exists for this email, a password reset code has been sent.',
            'data': null,
          }),
          200,
        );
      }
      if (path.endsWith('/auth/reset-password')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['otp'] == '000000') {
          return http.Response(
            jsonEncode({
              'success': false,
              'message': 'Invalid verification OTP. 4 attempt(s) remaining.',
              'data': null,
            }),
            400,
          );
        }
        return http.Response(
          jsonEncode({
            'success': true,
            'message':
                'Password reset successfully. You can now sign in with your new password.',
            'data': null,
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    });

    final api = ApiService(httpClient: mockClient);
    final forgotMsg = await api.forgotPassword(email: 'student1@univ.edu');
    expect(forgotMsg, contains('password reset code'));

    expect(
      () => api.forgotPassword(email: 'cooldown@univ.edu'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 429)
            .having((e) => e.message, 'message', contains('48 seconds')),
      ),
    );

    expect(
      () => api.resetPassword(
        email: 'student1@univ.edu',
        otp: '000000',
        newPassword: 'newPassword123',
      ),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 400)
            .having((e) => e.message, 'message', contains('Invalid verification OTP')),
      ),
    );

    final resetMsg = await api.resetPassword(
      email: 'student1@univ.edu',
      otp: '123456',
      newPassword: 'newPassword123',
    );
    expect(resetMsg, contains('Password reset successfully'));
  });

  testWidgets(
      'ForgotPassword flow accepts non-DU email, validates OTP & matching passwords, preserves inputs on 400, and returns to Sign In',
      (WidgetTester tester) async {
    final storage = _FakeTokenStorage();
    final api = _FakeApiService();
    final auth = AuthProvider(api, tokenStorage: storage);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppSettingsProvider()),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ],
        child: const MaterialApp(home: AuthScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Forgot Password? visible on Sign In tab, hidden on Register tab
    expect(find.text('Forgot Password?'), findsOneWidget);
    await tester.tap(find.text('Register Account'));
    await tester.pumpAndSettle();
    expect(find.text('Forgot Password?'), findsNothing);

    // Back to Sign In tab, type non-DU email, open Forgot Password
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'student1@univ.edu');
    await tester.ensureVisible(find.text('Forgot Password?'));
    await tester.tap(find.text('Forgot Password?'));
    await tester.pump();
    await tester.pump();

    // Prefilled email on Stage 1
    expect(find.text('Forgot Password'), findsOneWidget);
    expect(find.text('student1@univ.edu'), findsOneWidget);

    // Stage 1 -> Stage 2 for non-DU email
    await tester.ensureVisible(find.text('Send Reset Code'));
    await tester.tap(find.text('Send Reset Code'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Reset Password'), findsNWidgets(2)); // Title + Button
    expect(find.text('Resend Code (60s)'), findsOneWidget);
    expect(
      find.text('If an account exists for this email, a password reset code has been sent.'),
      findsOneWidget,
    );

    // Validate short OTP
    await tester.enterText(find.byType(TextField).at(0), '123');
    await tester.ensureVisible(find.text('Reset Password').last);
    await tester.tap(find.text('Reset Password').last);
    await tester.pump();
    expect(find.text('Please enter the 6-digit numeric reset code.'), findsOneWidget);

    // Validate mismatched passwords
    await tester.enterText(find.byType(TextField).at(0), '654321');
    await tester.enterText(find.byType(TextField).at(1), 'newpass123');
    await tester.enterText(find.byType(TextField).at(2), 'mismatch456');
    await tester.ensureVisible(find.text('Reset Password').last);
    await tester.tap(find.text('Reset Password').last);
    await tester.pump();
    expect(find.text('New password and confirmation do not match.'), findsOneWidget);

    // Backend 400 wrong OTP keeps inputs intact
    api.resetError = ApiException(
      'Invalid verification OTP. 4 attempt(s) remaining.',
      statusCode: 400,
    );
    await tester.enterText(find.byType(TextField).at(2), 'newpass123');
    await tester.ensureVisible(find.text('Reset Password').last);
    await tester.tap(find.text('Reset Password').last);
    await tester.pump();
    expect(find.text('Invalid verification OTP. 4 attempt(s) remaining.'), findsOneWidget);
    expect(find.text('654321'), findsOneWidget);

    // Valid OTP -> returns to Sign In tab with prefilled email and green success banner
    api.resetError = null;
    await tester.enterText(find.byType(TextField).at(0), '123456');
    await tester.ensureVisible(find.text('Reset Password').last);
    await tester.tap(find.text('Reset Password').last);
    await tester.pumpAndSettle();

    expect(find.text('Sign In to Campus Network'), findsOneWidget);
    expect(
      find.text('Password reset successfully. You can now sign in with your new password.'),
      findsOneWidget,
    );
    expect(find.text('student1@univ.edu'), findsOneWidget);
    expect(auth.isAuthenticated, isFalse);
    expect(storage.readToken(), isNull);
  });
}
