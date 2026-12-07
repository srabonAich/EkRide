import 'avatar_picker.dart';

class _StubAvatarPicker implements AvatarPicker {
  @override
  Future<PickedImageFile?> pickImage() async => null;
}

AvatarPicker createAvatarPicker() => _StubAvatarPicker();
