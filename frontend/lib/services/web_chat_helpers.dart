import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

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

Future<PickedWebFile?> pickWebFile({String accept = '*/*'}) async {
  final completer = Completer<PickedWebFile?>();
  final input = web.document.createElement('input') as web.HTMLInputElement;
  input.type = 'file';
  input.accept = accept;
  input.style.display = 'none';

  void onChange(web.Event _) {
    final files = input.files;
    if (files == null || files.length == 0) {
      input.remove();
      if (!completer.isCompleted) completer.complete(null);
      return;
    }

    final file = files.item(0);
    if (file == null) {
      input.remove();
      if (!completer.isCompleted) completer.complete(null);
      return;
    }

    final reader = web.FileReader();
    reader.onload = ((web.Event _) {
      try {
        final result = reader.result;
        if (result != null) {
          final byteBuffer = (result as JSArrayBuffer).toDart;
          final bytes = Uint8List.view(byteBuffer);
          final mime = file.type.isNotEmpty ? file.type : 'application/octet-stream';
          if (!completer.isCompleted) {
            completer.complete(PickedWebFile(
              name: file.name,
              mimeType: mime,
              size: file.size,
              bytes: bytes,
            ));
          }
        } else {
          if (!completer.isCompleted) completer.complete(null);
        }
      } catch (_) {
        if (!completer.isCompleted) completer.complete(null);
      } finally {
        input.remove();
      }
    }).toJS;

    reader.onerror = ((web.Event _) {
      input.remove();
      if (!completer.isCompleted) completer.complete(null);
    }).toJS;

    reader.readAsArrayBuffer(file);
  }

  input.addEventListener('change', onChange.toJS);
  web.document.body?.append(input);
  input.click();
  return completer.future;
}

void downloadWebFile(String url, String fileName) {
  final link = web.document.createElement('a') as web.HTMLAnchorElement;
  link.href = url;
  link.download = fileName;
  link.target = '_blank';
  link.style.display = 'none';
  web.document.body?.append(link);
  link.click();
  link.remove();
}

class WebVoiceRecorder {
  web.MediaRecorder? _recorder;
  web.MediaStream? _stream;
  final List<web.Blob> _chunks = [];
  Completer<PickedWebFile?>? _stopCompleter;

  Future<bool> start() async {
    try {
      final constraints = web.MediaStreamConstraints(audio: true.toJS);
      final stream = await web.window.navigator.mediaDevices.getUserMedia(constraints).toDart;
      _stream = stream;
      _chunks.clear();

      final recorder = web.MediaRecorder(stream);
      _recorder = recorder;

      recorder.ondataavailable = ((web.BlobEvent event) {
        if (event.data.size > 0) {
          _chunks.add(event.data);
        }
      }).toJS;

      recorder.onstop = ((web.Event _) {
        _handleStopAsync();
      }).toJS;

      recorder.start();
      return true;
    } catch (_) {
      _cleanupStream();
      return false;
    }
  }

  Future<void> _handleStopAsync() async {
    final completer = _stopCompleter;
    if (completer == null || completer.isCompleted) {
      _cleanupStream();
      return;
    }
    try {
      if (_chunks.isEmpty) {
        completer.complete(null);
        return;
      }
      final jsParts = _chunks.map((b) => b as JSAny).toList().toJS;
      final blob = web.Blob(jsParts, web.BlobPropertyBag(type: 'audio/webm'));
      final buffer = await blob.arrayBuffer().toDart;
      final bytes = Uint8List.view(buffer.toDart);
      final ts = DateTime.now().millisecondsSinceEpoch;
      completer.complete(PickedWebFile(
        name: 'voice_note_$ts.webm',
        mimeType: 'audio/webm',
        size: bytes.length,
        bytes: bytes,
      ));
    } catch (_) {
      if (!completer.isCompleted) completer.complete(null);
    } finally {
      _cleanupStream();
    }
  }

  Future<PickedWebFile?> stopAndCollect() async {
    final recorder = _recorder;
    if (recorder == null) return null;
    _stopCompleter = Completer<PickedWebFile?>();
    if (recorder.state != 'inactive') {
      recorder.stop();
    } else {
      _cleanupStream();
      if (!_stopCompleter!.isCompleted) _stopCompleter!.complete(null);
    }
    return _stopCompleter!.future;
  }

  void cancel() {
    _stopCompleter = null;
    try {
      if (_recorder != null && _recorder!.state != 'inactive') {
        _recorder!.stop();
      }
    } catch (_) {}
    _chunks.clear();
    _cleanupStream();
  }

  void _cleanupStream() {
    try {
      final tracks = _stream?.getTracks().toDart ?? [];
      for (final track in tracks) {
        track.stop();
      }
    } catch (_) {}
    _stream = null;
    _recorder = null;
  }
}

class WebAudioController {
  web.HTMLAudioElement? _audio;

  void play(String url, {required void Function() onEnded, void Function(double progress)? onProgress}) {
    stop();
    final audio = web.HTMLAudioElement();
    audio.src = url;
    audio.onended = ((web.Event _) {
      onEnded();
    }).toJS;
    audio.ontimeupdate = ((web.Event _) {
      if (onProgress != null && audio.duration > 0 && !audio.duration.isNaN) {
        onProgress((audio.currentTime / audio.duration).clamp(0.0, 1.0));
      }
    }).toJS;
    _audio = audio;
    audio.play();
  }

  void pause() {
    _audio?.pause();
  }

  void stop() {
    if (_audio != null) {
      _audio!.pause();
      _audio!.src = '';
      _audio = null;
    }
  }
}
