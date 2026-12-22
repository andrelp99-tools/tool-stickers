// BenitoSticker: pagina comune di scelta sticker. Carica le immagini da una
// fonte (TikTok, sticker ricevuti su WhatsApp...), l'utente sceglie quali
// tenere, poi vengono convertite e messe nei pacchetti (statici / animati).
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stickers/benito/pack_importer.dart';
import 'package:stickers/benito/sticker_clipboard.dart';
import 'package:stickers/benito/strings.dart';
import 'package:stickers/benito/ui/icons.dart';
import 'package:stickers/benito/ui/pack_sheets.dart';
import 'package:stickers/benito/ui/theme.dart';
import 'package:stickers/benito/ui/widgets.dart';
import 'package:stickers/benito/webp_codec.dart';
import 'package:stickers/src/constants.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/globals.dart';

/// Un'immagine candidata: [key] la riconosce tra un import e l'altro.
class CandidateImage {
  final String key;
  final Uint8List bytes;

  CandidateImage(this.key, this.bytes);
}

/// Carica le immagini; chiama [onProgress](fatte, totale, fallite) mentre procede.
typedef CandidateLoader = Future<List<CandidateImage>> Function(
    void Function(int done, int total, int failed) onProgress);

class _Item {
  final String key;
  final Uint8List bytes;
  bool selected;
  final bool alreadyImported;

  _Item(this.key, this.bytes, {required this.selected, required this.alreadyImported});
}

class SelectStickersPage extends StatefulWidget {
  final CandidateLoader loader;

  /// Chiave SharedPreferences dove ricordare cosa è già stato importato.
  final String importedPrefsKey;
  final String baseTitle;
  final String animatedTitle;

  const SelectStickersPage({
    super.key,
    required this.loader,
    required this.importedPrefsKey,
    required this.baseTitle,
    required this.animatedTitle,
  });

  @override
  State<SelectStickersPage> createState() => _SelectStickersPageState();
}

class _SelectStickersPageState extends State<SelectStickersPage> {
  final List<_Item> _items = [];
  int _done = 0;
  int _failed = 0;
  bool _downloading = true;
  bool _converting = false;
  int _converted = 0;

  @override
  void initState() {
    super.initState();
    _download();
  }

  int _total = 0;

  Future<void> _download() async {
    final prefs = await SharedPreferences.getInstance();
    final imported = (prefs.getStringList(widget.importedPrefsKey) ?? []).toSet();
    List<CandidateImage> loaded = [];
    try {
      loaded = await widget.loader((done, total, failed) {
        if (!mounted) return;
        setState(() {
          _done = done;
          _total = total;
          _failed = failed;
        });
      });
    } catch (e) {
      debugPrint('BenitoSticker: caricamento fallito: $e');
    }
    final seen = <String>{};
    for (final c in loaded) {
      if (!seen.add(c.key)) continue;
      final already = imported.contains(c.key);
      _items.add(_Item(c.key, c.bytes, selected: !already, alreadyImported: already));
    }
    if (mounted) setState(() => _downloading = false);
  }

  int get _selectedCount => _items.where((i) => i.selected).length;

  /// "Aggiungi N a…": in automatico (pacchetti della fonte) o in un pacchetto scelto.
  Future<void> _chooseTarget() async {
    final choice = await showTargetSheet(context, auto: widget.baseTitle);
    if (choice != null && mounted) await _import(choice.pack);
  }

  Future<void> _import(StickerPack? target) async {
    final chosen = _items.where((i) => i.selected).toList();
    setState(() {
      _converting = true;
      _converted = 0;
    });
    final processed = <ProcessedSticker>[];
    final keys = <String>[];
    var failed = 0;
    for (final item in chosen) {
      try {
        processed.add(await convertToSticker(item.bytes, mediaCacheDir));
        keys.add(item.key);
      } catch (e) {
        debugPrint('BenitoSticker: conversione fallita ${item.key}: $e');
        failed++;
      }
      if (mounted) setState(() => _converted++);
    }

    // Con un pacchetto scelto, quelli dell'altro tipo vanno in "Nome animati" / "Nome fissi"
    final summary = target != null
        ? await pasteStickersInto(target, [for (final p in processed) (p.data, p.animated, p.emojis ?? ['❤'])])
        : await addStickersToPacks(
            processed,
            baseTitle: widget.baseTitle,
            animatedTitle: widget.animatedTitle,
          );

    final prefs = await SharedPreferences.getInstance();
    final imported = (prefs.getStringList(widget.importedPrefsKey) ?? []).toSet()..addAll(keys);
    await prefs.setStringList(widget.importedPrefsKey, imported.toList());

    if (!mounted) return;
    setState(() => _converting = false);
    final tooFew = packs.any((p) => summary.packTitles.contains(p.title) && p.stickers.length < 3);
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(BStr.importDone),
        content: Text([
          BStr.importSummary(summary.added, summary.packTitles),
          if (failed > 0) BStr.failedN(failed),
          if (tooFew) BStr.tooFewWarning,
        ].join('\n\n')),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(BStr.ok))],
      ),
    );
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final total = _total;
    return Scaffold(
      appBar: AppBar(
        title: Text(BStr.chooseStickers),
        actions: [
          if (!_downloading && _items.isNotEmpty)
            TextButton(
              onPressed: _converting
                  ? null
                  : () => setState(() {
                        final all = _selectedCount < _items.length;
                        for (final i in _items) {
                          i.selected = all;
                        }
                      }),
              child: Text(_selectedCount < _items.length ? BStr.selectAll : BStr.selectNone),
            ),
        ],
        bottom: (_downloading || _converting)
            ? PreferredSize(
                preferredSize: const Size.fromHeight(4),
                child: LinearProgressIndicator(
                  value: _downloading
                      ? (total == 0 ? null : _done / total)
                      : (_selectedCount == 0 ? null : _converted / _selectedCount),
                ),
              )
            : null,
      ),
      body: Column(
        children: [
          if (_downloading || _converting || _failed > 0)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _downloading
                    ? '${BStr.downloading} $_done/$total'
                    : _converting
                        ? '${BStr.converting} $_converted/$_selectedCount'
                        : BStr.failedN(_failed),
              ),
            ),
          Expanded(
            child: !_downloading && _items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(BStr.nothingDownloaded, textAlign: TextAlign.center),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 110,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                    ),
                    itemCount: _items.length,
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      final c = BColors.of(context);
                      return StickerCell(
                        label: BStr.stickerN(index + 1) + (item.alreadyImported ? ', ${BStr.alreadyImported}' : ''),
                        selected: item.selected,
                        onTap: _converting ? null : () => setState(() => item.selected = !item.selected),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(14)),
                          child: Stack(fit: StackFit.expand, children: [
                            Image.memory(
                              item.bytes,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                              cacheWidth: 330,
                              errorBuilder: (_, __, ___) => Icon(BIcons.photo, color: c.mut),
                            ),
                            if (item.alreadyImported)
                              Align(
                                alignment: Alignment.bottomCenter,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(color: c.btn, borderRadius: BorderRadius.circular(8)),
                                  child: Text(BStr.alreadyImported,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 11, color: c.onBtn)),
                                ),
                              ),
                          ]),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: _downloading || _items.isEmpty
          ? null
          : FootBar(
              child: BigButton(BStr.addNTo(_selectedCount),
                  icon: BIcons.folderPlus, onTap: _converting || _selectedCount == 0 ? null : _chooseTarget),
            ),
    );
  }
}
