import 'dart:typed_data';
import 'avatar_picker_stub.dart'
    if (dart.library.js_interop) 'avatar_picker_web.dart';

class PickedImageFile {
  final String name;
  final String mimeType;
  final Uint8List bytes;

  const PickedImageFile({
    required this.name,
    required this.mimeType,
    required this.bytes,
  });
}

abstract class AvatarPicker {
  factory AvatarPicker() => createAvatarPicker();

  Future<PickedImageFile?> pickImage();
}
