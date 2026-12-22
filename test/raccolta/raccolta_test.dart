import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stickers/benito/raccolta/copia_pc.dart';
import 'package:stickers/benito/raccolta/doppioni.dart';
import 'package:stickers/benito/raccolta/raccolta.dart';
import 'package:stickers/benito/raccolta/sticker_info.dart';
import 'package:stickers/src/constants.dart';
import 'package:stickers/src/data/sticker.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/globals.dart';
import 'package:stickers/src/settings/settings_controller.dart';
import 'package:stickers/src/settings/settings_service.dart';

import 'finto_whatsapp.dart';

/// Ogg Opus minimo: intestazione e una pagina finale che dichiara la durata.
Uint8List fakeOpus(int ms) {
  final b = Uint8List(47 + 27);
  b.setAll(0, 'OggS'.codeUnits);
  b.setAll(28, 'OpusHead'.codeUnits);
  b.setAll(47, 'OggS'.codeUnits);
  ByteData.sublistView(b).setInt64(47 + 6, ms * 48, Endian.little);
  return b;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late FakeWhatsApp wa;
  late Raccolta r;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('raccolta');
    packsDir = '${tmp.path}/packs';
    mediaCacheDir = '${tmp.path}/media';
    exportCacheDir = '${tmp.path}/export';
    for (final d in [packsDir, mediaCacheDir, exportCacheDir]) {
      await Directory(d).create(recursive: true);
    }
    packs = [];
    SharedPreferences.setMockInitialValues({'locale': 'it', 'defaultAuthor': 'Prova'});
    final service = SettingsService();
    await service.waitForInit();
    settingsController = SettingsController(service);
    await settingsController.loadSettings();
    wa = FakeWhatsApp();
    r = Raccolta.forTest('${tmp.path}/raccolta');
  });

  tearDown(() async {
    await r.save();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await tmp.delete(recursive: true);
  });

  CollectedSticker item(String file) => [...r.todo, ...r.discarded, ...r.packed].singleWhere((s) => s.sha == wa.sha(file));

  group('intestazione', () {
    test('misure, emoji e animazione', () {
      final palla = readStickerInfo(fixture('palla'))!;
      expect((palla.width, palla.height, palla.animated), (512, 512, false));
      expect(palla.emojis, ['⚽', '😂']);
      expect(readStickerInfo(fixture('fuoco_animato'))!.animated, isTrue);
      expect(readStickerInfo(fixture('birra_si'))!.emojis, isEmpty);
    });

    test('file rotti', () {
      expect(readStickerInfo(Uint8List(0)), isNull);
      expect(readStickerInfo(Uint8List.fromList(utf8.encode('non sono uno sticker, davvero'))), isNull);
    });
  });

  test('uguali se ricompressi, diversi se cambia la scritta', () async {
    Future<Uint8List> sig(String n) async => (await stickerSignature(fixture(n)))!;
    expect(sameSticker(await sig('palla'), await sig('palla_ricompressa')), isTrue);
    expect(sameSticker(await sig('birra_si'), await sig('birra_no')), isFalse);
  });

  test('un animato e un fisso con la stessa immagine non sono doppioni', () {
    final s = Uint8List(signatureLength);
    expect(groupSame([(id: 'a', animated: false, signature: s), (id: 'b', animated: true, signature: s)]),
        {'a': 'a', 'b': 'b'});
  });

  group('lettura da WhatsApp', () {
    test('prende tutto, poi solo i nuovi', () async {
      wa.add('palla');
      wa.add('birra_si');
      expect(await r.sync(), 0);
      expect(r.todo, hasLength(2));
      wa.copied.clear();
      wa.add('birra_no');
      await r.sync();
      expect(r.todo, hasLength(3));
      expect(wa.copied, ['birra_no.webp']);
    });

    test('un file illeggibile non ferma gli altri', () async {
      wa.add('palla');
      wa.broken.add('palla.webp');
      wa.add('birra_si');
      expect(await r.sync(), 1);
      expect(r.todo, hasLength(1));
      wa.broken.clear();
      expect(await r.sync(), 0);
      expect(r.todo, hasLength(2));
    });

    test('i da ordinare restano se WhatsApp li cancella, gli scartati no', () async {
      wa.add('palla');
      wa.add('birra_si');
      wa.add('birra_no');
      await r.sync();
      r.setState([item('birra_si')], StickerState.discarded);
      final gone = r.pathOf(item('birra_si'));
      wa.files.removeWhere((n, _) => n != 'birra_no.webp');
      await r.sync();
      expect(r.todo, hasLength(2));
      expect(r.discarded, isEmpty);
      expect(File(gone).existsSync(), isFalse);
    });

    test('cartella vuota per errore: non dimentica gli scartati', () async {
      wa.add('palla');
      await r.sync();
      r.setState(r.todo, StickerState.discarded);
      wa.files.clear();
      await r.sync();
      expect(r.discarded, hasLength(1));
    });

    test('quelli importati con le versioni precedenti non tornano', () async {
      SharedPreferences.setMockInitialValues({
        'benito_wa_imported': ['palla.webp'],
      });
      wa.add('palla');
      wa.add('birra_si');
      await r.sync();
      expect(r.packed.single.sha, wa.sha('palla'));
      expect(r.todo.single.sha, wa.sha('birra_si'));
    });

    test('salvati riconosciuti solo con la seconda cartella', () async {
      wa.add('palla');
      wa.add('birra_si');
      wa.saved = [wa.sha('birra_si')];
      await r.sync();
      expect(r.saved, isEmpty);
      wa.savedReady = true;
      await r.refreshSaved();
      expect(r.saved.single.sha, wa.sha('birra_si'));
    });

    test('stato ritrovato alla riapertura', () async {
      wa.add('palla');
      wa.add('fuoco_animato');
      await r.sync();
      r.setState([item('palla')], StickerState.discarded);
      await r.save();
      final again = Raccolta.forTest('${tmp.path}/raccolta');
      await again.load();
      expect(again.discarded.single.sha, wa.sha('palla'));
      expect(again.animated.single.sha, wa.sha('fuoco_animato'));
    });
  });

  group('doppioni', () {
    test('resta il salvato, poi il più grande', () async {
      wa.add('palla');
      wa.add('palla_ricompressa');
      wa.add('birra_si');
      await r.sync();
      await r.findDuplicates();
      expect(r.duplicates.single.sha, wa.sha('palla_ricompressa'));
      wa.savedReady = true;
      wa.saved = [wa.sha('palla_ricompressa')];
      await r.refreshSaved();
      expect(r.duplicates.single.sha, wa.sha('palla'));
    });

    test('se scarti quello che resta, l\'altro non è più un doppione', () async {
      wa.add('palla');
      wa.add('palla_ricompressa');
      await r.sync();
      await r.findDuplicates();
      final undo = r.setState([item('palla')], StickerState.discarded);
      expect(r.duplicates, isEmpty);
      undo();
      expect(r.duplicates, hasLength(1));
    });

    test('uguale a uno già in un pacchetto', () async {
      final f = File('$packsDir/a.webp')..writeAsBytesSync(fixture('palla'));
      packs.add(StickerPack('Calcetto', 'Io', 'p1', [Sticker(f.path, ['⚽'])], '0', false));
      wa.add('palla_ricompressa');
      await r.sync();
      await r.findDuplicates();
      expect(r.duplicates.single.sha, wa.sha('palla_ricompressa'));
    });
  });

  group('metti in un pacchetto', () {
    test('divide fissi e animati, tiene byte ed emoji, e si annulla', () async {
      wa.add('palla');
      wa.add('fuoco_animato');
      await r.sync();
      final res = await r.putInPack(r.todo, newTitle: 'Calcetto');
      expect((res.added, res.failed), (2, 0));
      expect({for (final p in packs) p.title: p.animated}, {'Calcetto': false, 'Calcetto animati': true});
      final s = packs.first.stickers.single;
      expect(File(s.source).readAsBytesSync(), fixture('palla'));
      expect(s.emojis, ['⚽', '😂']);
      expect(r.todo, isEmpty);
      expect(r.packed, hasLength(2));
      res.undo();
      expect(packs, isEmpty);
      expect(r.todo, hasLength(2));
    });

    test('annulla lascia stare gli sticker che c\'erano già', () async {
      final f = File('$packsDir/a.webp')..writeAsBytesSync(fixture('birra_si'));
      packs.add(StickerPack('Bar', 'Io', 'p1', [Sticker(f.path, ['🍺'])], '0', false));
      wa.add('palla');
      await r.sync();
      final res = await r.putInPack(r.todo, target: packs.single);
      expect(packs.single.stickers, hasLength(2));
      res.undo();
      expect(packs.single.stickers.single.source, f.path);
      expect(f.existsSync(), isTrue);
    });
  });

  group('copia per il PC', () {
    Future<Directory> copy() async {
      final dir = await Directory('${tmp.path}/copia').create();
      await writePcCopy(r, dir);
      return dir;
    }

    setUp(() async {
      wa.add('palla');
      wa.add('birra_si');
      wa.add('birra_no');
      await r.sync();
      await r.putInPack([item('palla')], newTitle: 'Con: due/punti?');
      await r.putInPack([item('birra_no')], newTitle: 'con_ due_punti_');
    });

    test('cartelle con nomi validi su Windows', () async {
      final dir = await copy();
      final names = [for (final e in dir.listSync().whereType<Directory>()) e.path.split('/').last]..sort();
      expect(names, ['Con_ due_punti_', 'Da ordinare', 'con_ due_punti_ (2)']);
      expect(File('${dir.path}/Con_ due_punti_/01.webp').readAsBytesSync(), fixture('palla'));
    });

    test('riaperta sullo stesso telefono non aggiunge niente', () async {
      final dir = await copy();
      expect(await restorePcCopy(dir, raccolta: r), isTrue);
      expect(packs.map((p) => p.stickers.length), [1, 1]);
      expect(r.todo, hasLength(1));
    });

    test('su un telefono nuovo riporta pacchetti e da ordinare', () async {
      final dir = await copy();
      packs = [];
      await Directory(packsDir).delete(recursive: true);
      await Directory(packsDir).create();
      final fresh = Raccolta.forTest('${tmp.path}/nuovo');
      expect(await restorePcCopy(dir, raccolta: fresh), isTrue);
      expect(packs.map((p) => p.title), ['Con: due/punti?', 'con_ due_punti_']);
      expect(packs.first.stickers.single.emojis, ['⚽', '😂']);
      expect(File(packs.first.stickers.single.source).readAsBytesSync(), fixture('palla'));
      expect(fresh.todo.single.sha, wa.sha('birra_si'));
      await fresh.save();
    });

    test('il suono va e torna, uno non valido resta fuori', () async {
      final sound = File('${tmp.path}/suono.opus')..writeAsBytesSync(fakeOpus(3000));
      final bad = File('${tmp.path}/rotto.opus')..writeAsBytesSync([1, 2, 3]);
      packs[0].stickers.single.sound = sound.path;
      packs[1].stickers.single.sound = bad.path;
      final dir = await copy();
      expect(File('${dir.path}/Con_ due_punti_/01.opus').readAsBytesSync(), sound.readAsBytesSync());
      final emptied = packs.first..stickers.clear();
      packs = [emptied];
      expect(await restorePcCopy(dir, raccolta: r), isTrue);
      final back = packs.first.stickers.single.sound!;
      expect(back, startsWith(packsDir));
      expect(File(back).readAsBytesSync(), sound.readAsBytesSync());
      expect(packs.last.stickers.single.sound, isNull);

      packs = [];
      await restorePcCopy(dir, raccolta: r);
      expect(File(packs.first.stickers.single.sound!).readAsBytesSync(), sound.readAsBytesSync());
    });

    test('uno zip qualsiasi non viene preso per una copia', () async {
      expect(await restorePcCopy(await Directory('${tmp.path}/altro').create(), raccolta: r), isFalse);
    });

    test('un file che punta fuori dalla cartella viene ignorato', () async {
      final dir = await Directory('${tmp.path}/cattivo').create();
      File('${tmp.path}/segreto.webp').writeAsBytesSync(fixture('palla_ricompressa'));
      File('${dir.path}/benitosticker.json').writeAsStringSync(jsonEncode({
        'version': 1,
        'todo': [
          {'file': '../segreto.webp', 'sha': 'a' * 64, 'modified': 1},
        ],
        'packs': [
          {
            'id': '../../fuori', 'title': 'X', 'author': 'X', 'imageDataVersion': '1', 'animated': false,
            'stickers': [
              {'source': '../segreto.webp', 'emojis': ['❤']},
            ],
          },
        ],
      }));
      expect(await restorePcCopy(dir, raccolta: r), isTrue);
      expect(packs, hasLength(2));
      expect(r.todo, hasLength(1));
    });
  });

  test('cartella non leggibile: errore, non elenco vuoto', () async {
    wa.unreadable = true;
    await expectLater(r.sync(), throwsA(isA<PlatformException>()));
    expect(r.busy, isFalse);
  });
}
