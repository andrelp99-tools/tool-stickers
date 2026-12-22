// BenitoSticker: "Annulla" dopo un'eliminazione o uno spostamento.
//
// Prima dell'operazione si fotografa l'elenco dei pacchetti e si copiano i file di
// quelli che perderanno sticker. "Annulla" rimette tutto; vale solo l'ultima operazione.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:stickers/src/constants.dart';
import 'package:stickers/src/data/load_store.dart';
import 'package:stickers/src/data/sticker.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/globals.dart';

class UndoPoint {
  final List<StickerPack> _order;
  final Map<StickerPack, List<Sticker>> _stickers;
  final Map<StickerPack, String?> _trays;
  final List<StickerPack> _losing;
  final Directory _backup;

  UndoPoint._(this._order, this._stickers, this._trays, this._losing, this._backup);

  static String get _root => '$cacheDir/benito_undo';

  /// [losing]: i pacchetti di cui verranno cancellati dei file.
  static Future<UndoPoint> capture(List<StickerPack> losing) async {
    await purge();
    final backup = Directory('$_root/${DateTime.now().microsecondsSinceEpoch}');
    await backup.create(recursive: true);
    for (final p in losing) {
      final dir = Directory('$packsDir/${p.id}');
      if (dir.existsSync()) await _copyDir(dir, Directory('${backup.path}/${p.id}'));
    }
    return UndoPoint._(
      List.of(packs),
      {for (final p in packs) p: List.of(p.stickers)},
      {for (final p in packs) p: p.trayIcon},
      List.of(losing),
      backup,
    );
  }

  Future<void> restore() async {
    for (final p in _losing) {
      final saved = Directory('${_backup.path}/${p.id}');
      if (saved.existsSync()) await _copyDir(saved, Directory('$packsDir/${p.id}'), onlyMissing: true);
    }
    final leftovers = <String>{};
    for (final p in packs.where((p) => !_order.contains(p)).toList()) {
      // Pacchetti nati con l'operazione annullata
      final dir = Directory('$packsDir/${p.id}');
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    }
    for (final p in _order) {
      final before = _stickers[p]!;
      leftovers.addAll(p.stickers.where((s) => !before.contains(s)).map((s) => s.source));
      final changed = !packs.contains(p) || !listEquals(p.stickers, before);
      p.stickers
        ..clear()
        ..addAll(before);
      p.trayIcon = _trays[p];
      if (changed) p.onEdit();
    }
    for (final path in leftovers) {
      final f = File(path);
      if (f.existsSync()) f.deleteSync();
    }
    packs
      ..clear()
      ..addAll(_order);
    savePacks(packs);
    await purge();
    homeState?.update();
  }

  /// Svuota le copie di sicurezza (a ogni nuova operazione e all'avvio).
  static Future<void> purge() async {
    final dir = Directory(_root);
    try {
      if (dir.existsSync()) await dir.delete(recursive: true);
    } catch (e) {
      debugPrint('BenitoSticker: copie di "Annulla" non svuotate ($e)');
    }
  }

  static Future<void> _copyDir(Directory from, Directory to, {bool onlyMissing = false}) async {
    await to.create(recursive: true);
    await for (final e in from.list(recursive: true, followLinks: false)) {
      final target = '${to.path}${e.path.substring(from.path.length)}';
      if (e is Directory) {
        await Directory(target).create(recursive: true);
      } else if (e is File && !(onlyMissing && File(target).existsSync())) {
        await File(target).parent.create(recursive: true);
        await e.copy(target);
      }
    }
  }
}
