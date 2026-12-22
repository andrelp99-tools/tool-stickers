// BenitoSticker: copia di tutta la raccolta in uno zip leggibile dal PC, una cartella per pacchetto
// più "Da ordinare". Il file benitosticker.json permette di riaprirla nell'app senza creare doppioni.
import 'dart:convert';
import 'dart:io';

import 'package:characters/characters.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_archive/flutter_archive.dart';
import 'package:stickers/benito/audio/sound_files.dart';
import 'package:stickers/benito/raccolta/raccolta.dart';
import 'package:stickers/benito/sticker_clipboard.dart';
import 'package:stickers/benito/raccolta/testi.dart';
import 'package:stickers/src/constants.dart';
import 'package:stickers/src/data/load_store.dart';
import 'package:stickers/src/data/sticker.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/globals.dart';

const _manifest = 'benitosticker.json';

/// Crea lo zip nella cache e lo restituisce.
Future<File> createPcCopy(Raccolta raccolta) async {
  final now = DateTime.now();
  final day = '${now.year}-${'${now.month}'.padLeft(2, '0')}-${'${now.day}'.padLeft(2, '0')}';
  final root = Directory('$exportCacheDir/copia_pc');
  if (await root.exists()) await root.delete(recursive: true);
  final dir = await Directory('${root.path}/file').create(recursive: true);
  await writePcCopy(raccolta, dir);
  final zip = File('${root.path}/BenitoSticker $day.zip');
  await ZipFile.createFromDirectory(sourceDir: dir, zipFile: zip);
  await dir.delete(recursive: true);
  return zip;
}

@visibleForTesting
Future<void> writePcCopy(Raccolta raccolta, Directory dir) async {
  final used = <String>{};
  final outPacks = <Map<String, Object?>>[];
  for (final pack in packs) {
    final folder = _freeName(pack.title, used);
    await Directory('${dir.path}/$folder').create();
    final json = pack.toJson();
    final stickers = <Map<String, Object?>>[];
    for (final s in pack.stickers) {
      final name = '$folder/${'${stickers.length + 1}'.padLeft(2, '0')}.webp';
      if (!await _copy(s.source, '${dir.path}/$name')) continue;
      final sound = name.replaceFirst(RegExp(r'\.webp$'), '.opus');
      final hasSound = s.sound != null && await _copy(s.sound!, '${dir.path}/$sound');
      stickers.add({'source': name, 'emojis': s.emojis, if (hasSound) 'sound': sound});
    }
    json['stickers'] = stickers;
    final tray = '$folder/icona.webp';
    json['trayIcon'] = pack.trayIcon != null && await _copy(pack.trayIcon!, '${dir.path}/$tray') ? tray : null;
    outPacks.add(json);
  }
  final todo = <Map<String, Object?>>[];
  final folder = _freeName(RStr.todo, used);
  await Directory('${dir.path}/$folder').create();
  for (final s in raccolta.todo) {
    final name = '$folder/${'${todo.length + 1}'.padLeft(4, '0')}.webp';
    if (await _copy(raccolta.pathOf(s), '${dir.path}/$name')) {
      todo.add({'file': name, 'sha': s.sha, 'modified': s.modified});
    }
  }
  await File('${dir.path}/$_manifest').writeAsString(jsonEncode({'version': 1, 'packs': outPacks, 'todo': todo}));
}

Future<bool> _copy(String from, String to) async {
  final f = File(from);
  if (!await f.exists()) return false;
  await f.copy(to);
  return true;
}

/// Nome di cartella valido anche su Windows e non ancora usato.
String _freeName(String title, Set<String> used) {
  var base = title.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_').trim().replaceAll(RegExp(r'[. ]+$'), '');
  if (base.length > 60) base = base.characters.take(60).toString().trim();
  if (base.isEmpty || RegExp(r'^(con|prn|aux|nul|com\d|lpt\d)(\..*)?$', caseSensitive: false).hasMatch(base)) {
    base = '_$base';
  }
  var name = base;
  for (var n = 2; !used.add(name.toLowerCase()); n++) {
    name = '$base ($n)';
  }
  return name;
}

/// Se [dir] è una copia fatta con [createPcCopy] la riporta nell'app e restituisce true.
/// Aggiunge solo quello che manca: non toglie né sostituisce niente.
Future<bool> restorePcCopy(Directory dir, {Raccolta? raccolta}) async {
  final manifest = File('${dir.path}/$_manifest');
  if (!await manifest.exists()) return false;
  final json = jsonDecode(await manifest.readAsString()) as Map<String, dynamic>;
  // Il file può arrivare da fuori: si leggono solo file dentro la cartella estratta.
  final root = await dir.resolveSymbolicLinks();
  Future<File?> inside(Object? name) async {
    if (name is! String) return null;
    final f = File('$root/$name');
    if (!await f.exists()) return null;
    return (await f.resolveSymbolicLinks()).startsWith('$root/') ? f : null;
  }

  final known = <int, List<Uint8List>>{};
  for (final p in packs) {
    for (final s in p.stickers) {
      final f = File(s.source);
      if (await f.exists()) known.putIfAbsent(await f.length(), () => []).add(await f.readAsBytes());
    }
  }
  bool have(Uint8List b) => known[b.length]?.any((k) => listEquals(k, b)) ?? false;

  for (final j in (json['packs'] as List).cast<Map<String, dynamic>>()) {
    final missing = <Sticker>[];
    final animated = j['animated'] == true;
    for (final s in (j['stickers'] as List).cast<Map<String, dynamic>>()) {
      final f = await inside(s['source']);
      if (f == null) continue;
      if (have(await f.readAsBytes())) continue;
      final sound = await inside(s['sound']);
      final soundOk = sound != null && await sound.length() <= maxSoundBytes && isValidSound(await sound.readAsBytes());
      missing.add(Sticker(f.path, (s['emojis'] as List).cast<String>(), sound: soundOk ? sound.path : null));
    }
    final id = j['id'];
    final existing = packs.where((p) => p.id == id).firstOrNull;
    if (existing != null) {
      if (missing.isNotEmpty) await copyStickersInto(existing, missing, animated);
      continue;
    }
    if (missing.isEmpty) continue;
    final safeId = id is String && RegExp(r'^\w[\w.\-]*$').hasMatch(id)
        ? id
        : 'pack_${DateTime.now().microsecondsSinceEpoch}';
    final tray = await inside(j['trayIcon']);
    final pack = StickerPack.fromJson({...j, 'id': safeId, 'stickers': const [], 'trayIcon': null});
    final packDir = await Directory('$packsDir/$safeId').create(recursive: true);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    for (var i = 0; i < missing.length; i++) {
      final path = '${packDir.path}/benito_${stamp}_$i';
      await File(missing[i].source).copy('$path.webp');
      final sound = await copySound(missing[i].sound, '$path.opus');
      pack.stickers.add(Sticker('$path.webp', missing[i].emojis, sound: sound));
    }
    if (tray != null) pack.trayIcon = (await tray.copy('${packDir.path}/tray_$stamp.webp')).path;
    packs.add(pack);
  }
  savePacks(packs);
  homeState?.update();

  final target = raccolta ?? Raccolta.instance;
  for (final t in (json['todo'] as List).cast<Map<String, dynamic>>()) {
    final f = await inside(t['file']);
    final sha = t['sha'];
    if (f == null || sha is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) continue;
    await target.restore(sha, (t['modified'] as num).toInt(), f);
  }
  target.restored();
  return true;
}
