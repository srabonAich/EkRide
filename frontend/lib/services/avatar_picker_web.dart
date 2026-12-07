import 'dart:async';
import 'dart:js_interop';
import 'avatar_picker.dart';

@JS('document.createElement')
external _HtmlElement _createElement(String tagName);

@JS('document.body')
external _HtmlElement? get _documentBody;

@JS('window.addEventListener')
external void _addWindowListener(String event, JSFunction listener);

@JS('window.removeEventListener')
external void _removeWindowListener(String event, JSFunction listener);

extension type _HtmlElement(JSObject _) implements JSObject {
  external set type(String value);
  external set accept(String value);
  external _CssStyleDeclaration get style;
  external _FileList? get files;
  external void appendChild(_HtmlElement child);
  external void remove();
  external void click();
  external void addEventListener(String event, JSFunction listener);
}

extension type _CssStyleDeclaration(JSObject _) implements JSObject {
  external set display(String value);
}

extension type _FileList(JSObject _) implements JSObject {
  external int get length;
  external _BrowserFile? item(int index);
}

extension type _BrowserFile(JSObject _) implements JSObject {
  external String get name;
  external String get type;
}

@JS('FileReader')
extension type _FileReader._(JSObject _) implements JSObject {
  external factory _FileReader();
  external JSAny? get result;
  external void readAsArrayBuffer(_BrowserFile file);
  external void addEventListener(String event, JSFunction listener);
}

class _WebAvatarPicker implements AvatarPicker {
  @override
  Future<PickedImageFile?> pickImage() {
    final completer = Completer<PickedImageFile?>();
    final input = _createElement('input')
      ..type = 'file'
      ..accept = 'image/jpeg,image/png,image/webp';
    input.style.display = 'none';
    _documentBody?.appendChild(input);

    JSFunction? focusListener;
    Timer? cancelFallbackTimer;

    void finish(PickedImageFile? result) {
      cancelFallbackTimer?.cancel();
      if (focusListener != null) {
        _removeWindowListener('focus', focusListener!);
        focusListener = null;
      }
      input.remove();
      if (!completer.isCompleted) {
        completer.complete(result);
      }
    }

    input.addEventListener(
      'change',
      ((JSAny? _) {
        cancelFallbackTimer?.cancel();
        final files = input.files;
        if (files == null || files.length == 0) {
          finish(null);
          return;
        }
        final file = files.item(0);
        if (file == null) {
          finish(null);
          return;
        }
        final reader = _FileReader();
        reader.addEventListener(
          'loadend',
          ((JSAny? _) {
            final res = reader.result;
            if (res == null) {
              finish(null);
              return;
            }
            final bytes = (res as JSArrayBuffer).toDart.asUint8List();
            finish(
              PickedImageFile(
                name: file.name,
                mimeType: file.type,
                bytes: bytes,
              ),
            );
          }).toJS,
        );
        reader.addEventListener(
          'error',
          ((JSAny? _) => finish(null)).toJS,
        );
        reader.readAsArrayBuffer(file);
      }).toJS,
    );

    input.addEventListener(
      'cancel',
      ((JSAny? _) => finish(null)).toJS,
    );

    focusListener = ((JSAny? _) {
      cancelFallbackTimer?.cancel();
      cancelFallbackTimer = Timer(const Duration(milliseconds: 400), () {
        final files = input.files;
        if (files == null || files.length == 0) {
          finish(null);
        }
      });
    }).toJS;
    _addWindowListener('focus', focusListener!);

    input.click();
    return completer.future;
  }
}

AvatarPicker createAvatarPicker() => _WebAvatarPicker();
