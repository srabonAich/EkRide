import 'dart:typed_data';

class PickedWebFile {
  final String name;
  final String mimeType;
  final int size;
  final Uint8List bytes;

  PickedWebFile({
    required this.name,
    required this.mimeType,
    required this.size,
    required this.bytes,
  });
}

Future<PickedWebFile?> pickWebFile({String accept = '*/*'}) async => null;

void downloadWebFile(String url, String fileName) {}

class WebVoiceRecorder {
  Future<bool> start() async => false;
  Future<PickedWebFile?> stopAndCollect() async => null;
  void cancel() {}
}

class WebAudioController {
  void play(
    String url, {
    required void Function() onEnded,
    void Function(double progress)? onProgress,
  }) {}

  void pause() {}
  void stop() {}
}
