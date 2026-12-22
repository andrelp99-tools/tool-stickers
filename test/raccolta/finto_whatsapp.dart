// Finta cartella di WhatsApp: risponde ai metodi di BenitoChannels.kt.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List fixture(String name) => File('test/raccolta/fixtures/$name.webp').readAsBytesSync();

class FakeWhatsApp {
  final Map<String, Uint8List> files = {};
  final Set<String> broken = {};
  final List<String> copied = [];
  List<String> saved = [];
  bool ready = true, savedReady = false, unreadable = false;
  int _time = 1000;
  final Map<String, int> _modified = {};

  FakeWhatsApp() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('it.andrelp99.benito/main'), _handle);
  }

  void add(String name, {String? as}) {
    files['${as ?? name}.webp'] = fixture(name);
    _modified['${as ?? name}.webp'] = _time++;
  }

  /// Al posto dello SHA-256 vero: 64 cifre che dipendono dal contenuto.
  String sha(String name) => _sha(fixture(name));

  String _sha(Uint8List b) => b.fold<int>(7, (h, v) => (h * 31 + v) & 0xffffffffffff).toRadixString(16).padLeft(64, '0');

  Future<Object?> _handle(MethodCall call) async {
    switch (call.method) {
      case 'waFolderReady':
        return call.arguments['saved'] == true ? savedReady : ready;
      case 'waPickFolder':
        return call.arguments['saved'] == true ? savedReady = true : ready = true;
      case 'waListStickers':
        if (unreadable) throw PlatformException(code: 'BENITO_ERROR');
        return [
          for (final MapEntry(key: n, value: b) in files.entries)
            {'id': n, 'name': n, 'size': b.length, 'modified': _modified[n]},
        ];
      case 'waCopyStickers':
        return [
          for (final id in (call.arguments['ids'] as List).cast<String>())
            broken.contains(id) ? null : _copy(id, call.arguments['dir'] as String),
        ];
      case 'waListSaved':
        return saved;
    }
    return null;
  }

  String _copy(String id, String dir) {
    copied.add(id);
    final sha = _sha(files[id]!);
    File('$dir/$sha.webp').writeAsBytesSync(files[id]!);
    return sha;
  }
}
