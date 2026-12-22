// BenitoSticker: raccolta degli sticker di WhatsApp. Ne tiene una copia nell'app (WhatsApp cancella
// il file insieme alla chat) e ricorda per ognuno se è da ordinare, scartato o già in un pacchetto.
// Le cartelle di WhatsApp sono aperte in sola lettura: qui non si cancella niente da WhatsApp.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stickers/benito/raccolta/doppioni.dart';
import 'package:stickers/benito/raccolta/sticker_info.dart';
import 'package:stickers/benito/sticker_clipboard.dart';
import 'package:stickers/benito/webp_codec.dart';
import 'package:stickers/src/constants.dart';
import 'package:stickers/src/data/load_store.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/globals.dart';

const _channel = MethodChannel('it.andrelp99.benito/main');
const _copyBatch = 24;

enum StickerState { todo, discarded, packed }

class CollectedSticker {
  /// SHA-256 del file originale: è anche il nome che WhatsApp dà agli sticker salvati.
  final String sha;
  final int modified;
  final int size;
  final StickerInfo info;
  StickerState state;

  CollectedSticker(this.sha, this.modified, this.size, this.info, this.state);

  Map<String, Object?> toJson() => {
        'sha': sha,
        'modified': modified,
        'size': size,
        'w': info.width,
        'h': info.height,
        'animated': info.animated,
        'emojis': info.emojis,
        'state': state.name,
      };

  factory CollectedSticker.fromJson(Map<String, dynamic> j) => CollectedSticker(
        j['sha'],
        j['modified'],
        j['size'],
        StickerInfo(j['w'], j['h'], j['animated'], (j['emojis'] as List).cast<String>()),
        StickerState.values.byName(j['state']),
      );
}

/// Esito di "Metti in un pacchetto".
class PutResult {
  final int added;
  final int failed;
  final List<String> packTitles;
  final VoidCallback undo;

  PutResult(this.added, this.failed, this.packTitles, this.undo);
}

class Raccolta extends ChangeNotifier {
  Raccolta._();

  static final instance = Raccolta._();

  @visibleForTesting
  Raccolta.forTest(String dir) : _dir = dir;

  String? _dir;
  Future<void>? _loading;
  Future<void> _writing = Future.value();

  final Map<String, CollectedSticker> _items = {};

  /// Nome del file di WhatsApp -> (dimensione e data, sha): evita di ricopiare quelli già presi.
  final Map<String, (String, String)> _files = {};
  Set<String> _saved = {};
  Map<String, Uint8List> _signatures = {};
  Map<String, String> _groups = {};

  /// Sticker già nei pacchetti, visti dall'ultima ricerca dei doppioni.
  Set<String> _packGroups = {};

  bool _busy = false;
  int done = 0;
  int total = 0;

  /// Vero mentre copia gli sticker nuovi da WhatsApp.
  bool get busy => _busy;

  /// Vero mentre cerca i doppioni.
  bool searching = false;

  String pathOf(CollectedSticker s) => '$_dir/${s.sha}.webp';

  List<CollectedSticker> _where(bool Function(CollectedSticker) test) =>
      _items.values.where(test).toList()..sort((a, b) => b.modified.compareTo(a.modified));

  List<CollectedSticker> get todo => _where((s) => s.state == StickerState.todo);
  List<CollectedSticker> get discarded => _where((s) => s.state == StickerState.discarded);
  List<CollectedSticker> get packed => _where((s) => s.state == StickerState.packed);
  List<CollectedSticker> get animated => _where((s) => s.state == StickerState.todo && s.info.animated);
  List<CollectedSticker> get saved => _where((s) => s.state == StickerState.todo && _saved.contains(s.sha));

  /// Da ordinare, ma uguali a uno già in un pacchetto o a un altro da ordinare (che resta).
  List<CollectedSticker> get duplicates {
    final seen = {..._packGroups};
    final out = <CollectedSticker>[];
    for (final s in _byQuality(todo)) {
      final group = _groups[s.sha];
      if (group != null && !seen.add(group)) out.add(s);
    }
    return out..sort((a, b) => b.modified.compareTo(a.modified));
  }

  /// Di due sticker uguali resta quello salvato in WhatsApp, poi il file più grande.
  List<CollectedSticker> _byQuality(List<CollectedSticker> list) => list
    ..sort((a, b) {
      final bySaved = (_saved.contains(b.sha) ? 1 : 0) - (_saved.contains(a.sha) ? 1 : 0);
      return bySaved != 0 ? bySaved : b.size.compareTo(a.size);
    });

  // --- Lettura e salvataggio ---

  Future<void> load() => _loading ??= _load().onError((Object e, StackTrace st) {
        _loading = null;
        Error.throwWithStackTrace(e, st);
      });

  Future<void> _load() async {
    _dir ??= '${(await getApplicationDocumentsDirectory()).path}/raccolta';
    await Directory(_dir!).create(recursive: true);
    final index = File('$_dir/raccolta.json');
    if (await index.exists()) {
      final json = jsonDecode(await index.readAsString()) as Map<String, dynamic>;
      for (final j in json['stickers'] as List) {
        final s = CollectedSticker.fromJson(j);
        _items[s.sha] = s;
      }
      (json['files'] as Map<String, dynamic>).forEach((name, v) => _files[name] = (v[0], v[1]));
      _saved = (json['saved'] as List).cast<String>().toSet();
    }
    final signatures = File('$_dir/firme.json');
    if (await signatures.exists()) {
      final json = jsonDecode(await signatures.readAsString()) as Map<String, dynamic>;
      _signatures = json.map((k, v) => MapEntry(k, base64Decode(v)));
    }
  }

  Future<void> save() => _write(
        'raccolta.json',
        () => {
          'stickers': [for (final s in _items.values) s.toJson()],
          'files': _files.map((name, v) => MapEntry(name, [v.$1, v.$2])),
          'saved': _saved.toList(),
        },
      );

  /// Una scrittura alla volta, su un file provvisorio: se l'app si chiude a metà resta il file vecchio.
  Future<void> _write(String name, Object Function() data) => _writing = _writing.then((_) async {
        try {
          final tmp = File('$_dir/$name.tmp');
          await tmp.writeAsString(jsonEncode(data()), flush: true);
          await tmp.rename('$_dir/$name');
        } catch (e) {
          debugPrint('BenitoSticker: $name non salvato: $e');
        }
      });

  // --- Cartelle di WhatsApp ---

  Future<bool> folderReady({bool saved = false}) async =>
      await _channel.invokeMethod<bool>('waFolderReady', {'saved': saved}) ?? false;

  /// Apre il selettore di Android già sulla cartella giusta. Falso se annullato.
  Future<bool> pickFolder({bool saved = false}) async =>
      await _channel.invokeMethod<bool>('waPickFolder', {'saved': saved}) ?? false;

  /// Copia gli sticker nuovi da WhatsApp. Restituisce quanti non si sono potuti leggere.
  Future<int> sync() async {
    if (_busy) return 0;
    _busy = true;
    done = total = 0;
    notifyListeners();
    try {
      await load();
      final list = (await _channel.invokeListMethod<Map<Object?, Object?>>('waListStickers'))!;
      final fresh = [
        for (final f in list)
          if (_files[f['name']]?.$1 != _stamp(f)) f,
      ];
      total = fresh.length;
      notifyListeners();
      // Quelli già importati con le versioni precedenti dell'app non tornano fra i "da ordinare".
      final prefs = await SharedPreferences.getInstance();
      final already = (prefs.getStringList('benito_wa_imported') ?? const []).toSet();
      var failed = 0;
      for (var i = 0; i < fresh.length; i += _copyBatch) {
        final batch = fresh.sublist(i, (i + _copyBatch).clamp(0, fresh.length));
        final shas = (await _channel.invokeListMethod<String?>('waCopyStickers', {
          'ids': [for (final f in batch) f['id']],
          'dir': _dir,
        }))!;
        final infos = await compute(_readInfos, [for (final sha in shas) sha == null ? null : '$_dir/$sha.webp']);
        for (var j = 0; j < batch.length; j++) {
          final sha = shas[j], info = infos[j], f = batch[j];
          if (sha == null || info == null) {
            failed++;
            if (sha != null && !_items.containsKey(sha)) await _deleteFile(sha);
            continue;
          }
          final name = f['name'] as String;
          _files[name] = (_stamp(f), sha);
          _items.putIfAbsent(
            sha,
            () => CollectedSticker(sha, f['modified'] as int, f['size'] as int, info,
                already.contains(name) ? StickerState.packed : StickerState.todo),
          );
        }
        done = i + batch.length;
        notifyListeners();
      }
      if (list.isNotEmpty) await _forgetGone({for (final f in list) f['name'] as String});
      if (await folderReady(saved: true)) await _readSaved();
      await save();
      return failed;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  static String _stamp(Map<Object?, Object?> f) => '${f['size']}:${f['modified']}';

  /// Gli scartati e i già ordinati che WhatsApp non ha più non servono. Quelli da ordinare restano.
  Future<void> _forgetGone(Set<String> present) async {
    _files.removeWhere((name, _) => !present.contains(name));
    final alive = {for (final (_, sha) in _files.values) sha};
    final gone = [
      for (final s in _items.values)
        if (s.state != StickerState.todo && !alive.contains(s.sha)) s.sha,
    ];
    for (final sha in gone) {
      _items.remove(sha);
      _signatures.remove(sha);
      await _deleteFile(sha);
    }
  }

  Future<void> _deleteFile(String sha) async {
    final f = File('$_dir/$sha.webp');
    if (await f.exists()) await f.delete();
  }

  Future<void> _readSaved() async {
    try {
      _saved = (await _channel.invokeListMethod<String>('waListSaved'))!.toSet();
    } on PlatformException catch (e) {
      debugPrint('BenitoSticker: salvati di WhatsApp non leggibili: $e');
    }
  }

  /// Rilegge l'elenco dei salvati, dopo aver autorizzato la seconda cartella.
  Future<void> refreshSaved() async {
    await _readSaved();
    await save();
    notifyListeners();
  }

  // --- Doppioni ---

  /// Calcola le firme che mancano e raggruppa gli sticker uguali, pacchetti compresi.
  Future<void> findDuplicates() async {
    if (searching) return;
    searching = true;
    notifyListeners();
    try {
      final inPacks = {
        for (final p in packs)
          for (final s in p.stickers) s.source: p.animated,
      };
      var added = 0;
      Future<Uint8List?> signature(String key, String path) async {
        final known = _signatures[key];
        if (known != null) return known;
        final file = File(path);
        if (!await file.exists()) return null;
        final sig = await stickerSignature(await file.readAsBytes());
        if (sig != null) {
          _signatures[key] = sig;
          added++;
        }
        return sig;
      }

      final candidates = <Candidate>[];
      for (final MapEntry(key: path, value: animated) in inPacks.entries) {
        final sig = await signature(path, path);
        if (sig != null) candidates.add((id: path, animated: animated, signature: sig));
      }
      for (final s in _byQuality(todo + discarded)) {
        final sig = await signature(s.sha, pathOf(s));
        if (sig != null) candidates.add((id: s.sha, animated: s.info.animated, signature: sig));
      }
      _groups = await compute(groupSame, candidates);
      _packGroups = {for (final path in inPacks.keys) if (_groups[path] != null) _groups[path]!};
      final before = _signatures.length;
      _signatures.removeWhere((key, _) => !_items.containsKey(key) && !inPacks.containsKey(key));
      if (added > 0 || _signatures.length != before) {
        await _write('firme.json', () => _signatures.map((k, v) => MapEntry(k, base64Encode(v))));
      }
    } finally {
      searching = false;
      notifyListeners();
    }
  }

  // --- Azioni ---

  /// Cambia stato agli sticker e restituisce la funzione per annullare.
  VoidCallback setState(Iterable<CollectedSticker> stickers, StickerState state) {
    final before = {for (final s in stickers) s: s.state};
    void apply(StickerState Function(CollectedSticker) of) {
      for (final s in before.keys) {
        s.state = of(s);
      }
      unawaited(save());
      notifyListeners();
    }

    apply((_) => state);
    return () => apply((s) => before[s]!);
  }

  /// Mette gli sticker in [target], o in un pacchetto nuovo chiamato [newTitle].
  /// Animati e fissi si dividono da soli, e oltre 30 si continua in "Nome 2" (vedi sticker_clipboard.dart).
  Future<PutResult> putInPack(List<CollectedSticker> stickers, {StickerPack? target, String? newTitle}) async {
    final packIds = {for (final p in packs) p.id};
    final sources = {
      for (final p in packs)
        for (final s in p.stickers) s.source,
    };
    final ok = <CollectedSticker>[];
    final ready = <(Uint8List, bool, List<String>)>[];
    for (final s in stickers) {
      try {
        final bytes = await File(pathOf(s)).readAsBytes();
        final emojis = s.info.emojis.isEmpty ? const ['❤'] : s.info.emojis;
        if (s.info.readyForWhatsApp(bytes.length)) {
          ready.add((bytes, s.info.animated, List.of(emojis)));
        } else {
          final p = await convertToSticker(bytes, mediaCacheDir);
          ready.add((p.data, p.animated, List.of(emojis)));
        }
        ok.add(s);
      } catch (e) {
        debugPrint('BenitoSticker: ${s.sha} non convertito: $e');
      }
    }
    if (ready.isEmpty) return PutResult(0, stickers.length, const [], () {});

    final into = target ?? createEmptyPack(newTitle!, ready.every((r) => r.$2));
    final summary = await pasteStickersInto(into, ready);
    final undoState = setState(ok, StickerState.packed);
    return PutResult(summary.added, stickers.length - ok.length, summary.packTitles, () {
      for (final p in List.of(packs)) {
        final mine = {
          for (final s in p.stickers)
            if (!sources.contains(s.source)) s.source,
        };
        if (mine.isNotEmpty) removeStickers(p, mine);
        if (!packIds.contains(p.id) && p.stickers.isEmpty) {
          packs.remove(p);
          final dir = Directory('$packsDir/${p.id}');
          if (dir.existsSync()) dir.deleteSync(recursive: true);
        }
      }
      savePacks(packs);
      homeState?.update();
      undoState();
    });
  }

  /// Rimette fra i "da ordinare" uno sticker preso da una copia. Falso se c'era già.
  Future<bool> restore(String sha, int modified, File file) async {
    await load();
    if (_items.containsKey(sha)) return false;
    final bytes = await file.readAsBytes();
    final info = readStickerInfo(bytes);
    if (info == null) return false;
    await file.copy('$_dir/$sha.webp');
    _items[sha] = CollectedSticker(sha, modified, bytes.length, info, StickerState.todo);
    return true;
  }

  void restored() {
    unawaited(save());
    notifyListeners();
  }
}

List<StickerInfo?> _readInfos(List<String?> paths) => [
      for (final p in paths) p == null ? null : _infoOrOther(File(p).readAsBytesSync()),
    ];

/// PNG e GIF non hanno un'intestazione WebP: misure a zero, così verranno convertiti.
StickerInfo? _infoOrOther(Uint8List b) {
  if (b.length < 12) return null;
  final png = b[0] == 0x89 && b[1] == 0x50, gif = b[0] == 0x47 && b[1] == 0x49;
  return png || gif ? StickerInfo(0, 0, gif, const []) : readStickerInfo(b);
}
