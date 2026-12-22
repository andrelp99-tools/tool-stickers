import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:stickers/benito/audio/sound_files.dart';
import 'package:stickers/benito/sticker_clipboard.dart';
import 'package:stickers/src/constants.dart';
import 'package:stickers/src/data/sticker.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/globals.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stickers/src/settings/settings_controller.dart';
import 'package:stickers/src/settings/settings_service.dart';

/// Il minimo di un file .opus: prima pagina con OpusHead e ultima con la durata.
Uint8List opus(int ms, {int size = 200, int preSkip = 312}) {
  final b = Uint8List(size);
  b.setAll(0, 'OggS'.codeUnits);
  b.setAll(28, 'OpusHead'.codeUnits);
  b[38] = preSkip & 255;
  b[39] = preSkip >> 8;
  b.setAll(100, 'OggS'.codeUnits);
  ByteData.sublistView(b).setInt64(106, ms * 48 + preSkip, Endian.little);
  return b;
}

void main() {
  test('controlli di WhatsApp sull\'audio', () {
    expect(opusDurationMs(opus(4000)), 4000);
    expect(isValidSound(opus(10000)), isTrue);
    expect(isValidSound(opus(10001)), isFalse);
    expect(isValidSound(opus(0)), isFalse);
    expect(isValidSound(opus(4000, size: maxSoundBytes + 1)), isFalse);
    expect(isValidSound(Uint8List(200)), isFalse);
    expect(isValidSound(Uint8List(0)), isFalse);
  });

  test('versione di WhatsApp', () {
    expect(whatsAppSupportsSounds('2.26.48.10'), isTrue);
    expect(whatsAppSupportsSounds('2.26.48.9'), isFalse);
    expect(whatsAppSupportsSounds('2.26.50.1'), isTrue);
    expect(whatsAppSupportsSounds('2.25.99.99'), isFalse);
    expect(whatsAppSupportsSounds('2.27.1'), isTrue);
  });

  test('link YouTube condiviso', () {
    expect(youTubeLink('Guarda https://youtu.be/abc?si=1'), 'https://youtu.be/abc?si=1');
    expect(youTubeLink('https://www.youtube.com/watch?v=abc'), 'https://www.youtube.com/watch?v=abc');
    expect(youTubeLink('https://notyoutube.com/x'), isNull);
    expect(youTubeLink(null), isNull);
  });

  group('l\'audio segue lo sticker', () {
    late Directory dir;

    StickerPack pack(String id) {
      Directory('$packsDir/$id').createSync(recursive: true);
      final image = File('$packsDir/$id/a.webp')..writeAsBytesSync([1, 2, 3]);
      final sound = File('$packsDir/$id/a.opus')..writeAsBytesSync(opus(1000));
      return StickerPack(id, 'io', id, [Sticker(image.path, ['😀'], sound: sound.path)], '0', false);
    }

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final service = SettingsService();
      await service.waitForInit();
      settingsController = SettingsController(service);
      await settingsController.loadSettings();
      dir = Directory.systemTemp.createTempSync('benito');
      packsDir = '${dir.path}/packs';
      mediaCacheDir = '${dir.path}/media';
      Directory(mediaCacheDir).createSync();
      packs = [pack('uno'), pack('due')];
    });

    test('json', () {
      final s = packs[0].stickers[0];
      expect(Sticker.fromJson(s.toJson()).sound, s.sound);
      expect(Sticker('x', []).toJson().containsKey('sound'), isFalse);
      expect(Sticker.fromJson({'source': 'x', 'emojis': []}).sound, isNull);
    });

    test('copia, duplica, taglia e sposta', () async {
      final [uno, due] = packs;
      await copyStickersInto(due, uno.stickers, false);
      expect(due.stickers.length, 2);
      expect(due.stickers[1].sound, isNot(uno.stickers[0].sound));
      expect(isValidSound(File(due.stickers[1].sound!).readAsBytesSync()), isTrue);

      final copy = await duplicatePack(uno);
      expect(File(copy.stickers[0].sound!).existsSync(), isTrue);

      final old = uno.stickers[0].sound!;
      await StickerClipboard.instance.put(uno, uno.stickers, cut: true);
      await StickerClipboard.instance.pasteInto(due);
      expect(uno.stickers, isEmpty);
      expect(File(old).existsSync(), isFalse);
      expect(File(due.stickers[2].sound!).existsSync(), isTrue);

      await mergePack(copy, due, move: true);
      expect(File(due.stickers[3].sound!).existsSync(), isTrue);
    });
  });
}
