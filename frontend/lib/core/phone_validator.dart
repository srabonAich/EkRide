import 'dart:typed_data';

class PhoneValidator {
  static const String invalidBdPhoneMessage =
      'Please enter a valid 11-digit Bangladesh mobile number (e.g. 017XXXXXXXX or +88017XXXXXXXX)';

  static final RegExp _bdPhoneRegex = RegExp(r'^(?:\+?88)?01[3-9]\d{8}$');

  static String? validateOptionalBangladeshPhone(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }
    final compact = raw.trim().replaceAll(RegExp(r'[\s-]+'), '');
    if (!_bdPhoneRegex.hasMatch(compact)) {
      return invalidBdPhoneMessage;
    }
    return null;
  }
}

class AvatarFileValidator {
  static const int maxAvatarBytes = 2 * 1024 * 1024;

  static String? validateImageBytes(Uint8List bytes) {
    if (bytes.isEmpty) {
      return 'Selected image file is empty.';
    }
    if (bytes.length > maxAvatarBytes) {
      return 'Profile photo must not exceed 2 MB.';
    }
    if (!_hasSupportedImageSignature(bytes)) {
      return 'Only JPEG, PNG, and WebP images are allowed.';
    }
    return null;
  }

  static bool _hasSupportedImageSignature(Uint8List bytes) {
    final isJpeg = bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF;
    final isPng = bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A;
    final isWebP = bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50;
    return isJpeg || isPng || isWebP;
  }
}
