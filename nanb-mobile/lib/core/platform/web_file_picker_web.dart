import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'web_file_picker_base.dart';

/// Opens the browser's file dialog. Resolves to the chosen files, or an EMPTY
/// list when the user cancels — it always resolves, so a cancelled dialog can
/// never leave the caller waiting (and a screen stuck "busy") forever.
Future<List<PickedBrowserFile>> pickBrowserFiles({
  String accept = '',
  bool multiple = false,
}) {
  final done = Completer<List<PickedBrowserFile>>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..multiple = multiple;
  if (accept.isNotEmpty) input.accept = accept;

  void finish(List<PickedBrowserFile> files) {
    if (!done.isCompleted) done.complete(files);
  }

  List<PickedBrowserFile> chosen() {
    final files = input.files;
    if (files == null) return const <PickedBrowserFile>[];
    return <PickedBrowserFile>[
      for (var i = 0; i < files.length; i++) _BrowserFile(files.item(i)!),
    ];
  }

  input.onchange = ((web.Event _) => finish(chosen())).toJS;
  // Standard cancel signal (Chrome, Firefox 91+, Safari 16.4+).
  input.addEventListener('cancel', ((web.Event _) => finish(const [])).toJS);
  // Fallback for browsers/automation that never fire `cancel`: when focus comes
  // back to the page and nothing was chosen shortly after, treat it as cancel.
  late final JSFunction onFocus;
  onFocus = ((web.Event _) {
    web.window.removeEventListener('focus', onFocus);
    Future<void>.delayed(const Duration(milliseconds: 1500), () {
      final files = input.files;
      if (files == null || files.length == 0) finish(const []);
    });
  }).toJS;
  web.window.addEventListener('focus', onFocus);
  input.click();
  return done.future;
}

class _BrowserFile implements PickedBrowserFile {
  _BrowserFile(this._file);

  final web.File _file;

  @override
  String get name => _file.name;

  @override
  String get mimeType => _file.type;

  @override
  Future<int> length() async => _file.size;

  @override
  Future<List<int>> read(int start, int end) async {
    final buffer = await _file.slice(start, end).arrayBuffer().toDart;
    return buffer.toDart.asUint8List();
  }

  @override
  Future<void> release() async {}
}
