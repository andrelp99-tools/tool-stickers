// BenitoSticker: un pacchetto. Griglia degli sticker, tutte le azioni in vista,
// scelta di più sticker, "Annulla" al posto delle richieste di conferma.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stickers/benito/audio/sound_badge.dart';
import 'package:stickers/benito/pack_importer.dart';
import 'package:stickers/benito/sticker_clipboard.dart';
import 'package:stickers/benito/strings.dart';
import 'package:stickers/benito/ui/add_sheet.dart';
import 'package:stickers/benito/ui/editor_page.dart';
import 'package:stickers/benito/ui/icons.dart';
import 'package:stickers/benito/ui/pack_sheets.dart';
import 'package:stickers/benito/ui/theme.dart';
import 'package:stickers/benito/ui/undo.dart';
import 'package:stickers/benito/ui/widgets.dart';
import 'package:stickers/benito/whatsapp_send.dart';
import 'package:stickers/src/constants.dart';
import 'package:stickers/src/data/load_store.dart';
import 'package:stickers/src/data/sticker.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/globals.dart';

/// Copia o sposta [chosen] da [from] in [to], con "Annulla".
Future<void> transferStickers(
  ScaffoldMessengerState? messenger,
  StickerPack from,
  List<Sticker> chosen,
  StickerPack to, {
  required bool move,
  void Function()? onChanged,
}) async {
  final undo = await UndoPoint.capture(move ? [from] : []);
  final s = await copyStickersInto(to, chosen, from.animated);
  if (move) removeStickers(from, {for (final st in chosen) st.source});
  savePacks(packs);
  homeState?.update();
  onChanged?.call();
  showToast(
    messenger,
    move ? BStr.movedSummary(s.added, s.packTitles) : BStr.pastedSummary(s.added, s.packTitles),
    onUndo: () async {
      await undo.restore();
      onChanged?.call();
    },
  );
}

/// Elimina [chosen] da [pack], con "Annulla".
Future<void> deleteStickers(ScaffoldMessengerState? messenger, StickerPack pack, List<Sticker> chosen,
    {void Function()? onChanged}) async {
  final undo = await UndoPoint.capture([pack]);
  removeStickers(pack, {for (final s in chosen) s.source});
  homeState?.update();
  onChanged?.call();
  showToast(messenger, BStr.deletedN(chosen.length), onUndo: () async {
    await undo.restore();
    onChanged?.call();
  });
}

class BenitoPackPage extends StatefulWidget {
  final StickerPack pack;

  const BenitoPackPage(this.pack, {super.key});

  @override
  State<BenitoPackPage> createState() => _BenitoPackPageState();
}

class _BenitoPackPageState extends State<BenitoPackPage> {
  /// null = non si sta scegliendo
  Set<Sticker>? _sel;
  bool _busy = false;

  StickerPack get pack => widget.pack;

  @override
  void initState() {
    super.initState();
    WaStatus.instance.refresh([pack]);
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _sel?.removeWhere((s) => !pack.stickers.contains(s)));
  }

  /// Un'operazione alla volta; se qualcosa va storto lo dice invece di tacere.
  Future<void> _run(Future<void> Function(ScaffoldMessengerState? messenger) job) async {
    if (_busy) return;
    _busy = true;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await job(messenger);
    } catch (e) {
      showToast(messenger, e is StateError ? e.message : '$e');
    } finally {
      _busy = false;
      _refresh();
    }
  }

  void _toggle(Sticker s) {
    HapticFeedback.selectionClick();
    setState(() {
      final sel = _sel ??= {};
      if (!sel.remove(s)) sel.add(s);
    });
  }

  Future<void> _add() async {
    if (pack.stickers.length >= maxStickersPerPack) {
      showToast(ScaffoldMessenger.maybeOf(context), BStr.packFull);
      return;
    }
    await addFromGallery(context, video: pack.animated, pack: pack);
    _refresh();
  }

  Future<void> _open(Sticker s) async {
    await openStickerEditor(context, pack, s);
    _refresh();
  }

  Future<void> _copy(List<Sticker> which, {required bool cut}) => _run((m) async {
        await StickerClipboard.instance.put(pack, which, cut: cut);
        if (mounted) setState(() => _sel = null);
        showToast(m, cut ? BStr.cutN(which.length) : BStr.copiedN(which.length));
      });

  Future<void> _paste() => _run((m) async {
        final clip = StickerClipboard.instance;
        final sources = {for (final it in clip.items) it.sourcePackId};
        final undo = await UndoPoint.capture(
            clip.isCut ? [for (final p in packs) if (sources.contains(p.id)) p] : []);
        final s = await clip.pasteInto(pack);
        showToast(m, BStr.pastedSummary(s.added, s.packTitles), onUndo: () async {
          await undo.restore();
          _refresh();
        });
      });

  Future<void> _transferSelected({required bool move}) => _run((m) async {
        final chosen = [for (final s in pack.stickers) if (_sel!.contains(s)) s];
        final to = await pickPack(context, move ? BStr.moveToTitle : BStr.copyToTitle,
            animated: pack.animated, exclude: move ? pack : null);
        if (to == null) return;
        if (mounted) setState(() => _sel = null);
        await transferStickers(m, pack, chosen, to, move: move, onChanged: _refresh);
      });

  Future<void> _transferAll({required bool move}) => _run((m) async {
        final to = await pickPack(context, move ? BStr.moveToTitle : BStr.copyToTitle,
            animated: pack.animated, exclude: pack);
        if (to == null || !mounted) return;
        final nav = Navigator.of(context);
        final undo = await UndoPoint.capture(move ? [pack] : []);
        final s = await mergePack(pack, to, move: move);
        if (move) nav.pop();
        showToast(
          m,
          move ? BStr.movedSummary(s.added, s.packTitles) : BStr.pastedSummary(s.added, s.packTitles),
          onUndo: undo.restore,
        );
      });

  Future<void> _deleteSelected() => _run((m) async {
        final chosen = _sel!.toList();
        setState(() => _sel = null);
        await deleteStickers(m, pack, chosen, onChanged: _refresh);
      });

  Future<void> _deletePack() => _run((m) async {
        final nav = Navigator.of(context);
        final undo = await UndoPoint.capture([pack]);
        packs.remove(pack);
        final dir = Directory('$packsDir/${pack.id}');
        if (dir.existsSync()) await dir.delete(recursive: true);
        savePacks(packs);
        homeState?.update();
        nav.pop();
        showToast(m, BStr.packDeleted(pack.title), onUndo: undo.restore);
      });

  Future<void> _duplicate() => _run((m) async {
        final nav = Navigator.of(context);
        final copy = await duplicatePack(pack);
        nav.pushReplacementNamed('/pack', arguments: copy);
        showToast(m, BStr.duplicated);
      });

  Future<void> _sendToWhatsApp() => _run((_) async {
        await benitoAddToWhatsApp(pack, context);
        await WaStatus.instance.refresh([pack]);
      });

  @override
  Widget build(BuildContext context) {
    final pc = PackColors.of(pack);
    final selecting = _sel != null;
    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _sel = null);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: pc.on == Colors.white ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: Scaffold(
          body: ListenableBuilder(
            listenable: Listenable.merge([WaStatus.instance, StickerClipboard.instance]),
            builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ColoredBox(color: pc.color, child: SafeArea(bottom: false, child: _head(pc))),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    Container(
                      color: pc.color,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 22),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        _meta(pc),
                        const SizedBox(height: 14),
                        _grid(pc),
                      ]),
                    ),
                    if (!selecting) _tools(),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ]),
          ),
          bottomNavigationBar: ListenableBuilder(
            listenable: WaStatus.instance,
            builder: (context, _) => FootBar(child: selecting ? _selectionBar() : _whatsAppButton()),
          ),
        ),
      ),
    );
  }

  Widget _head(PackColor pc) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 8, 0),
        child: Row(children: [
          BIconButton(_sel != null ? BIcons.x : BIcons.arrowLeft, _sel != null ? BStr.close : BStr.back,
              color: pc.on,
              onTap: () => _sel != null ? setState(() => _sel = null) : Navigator.of(context).pop()),
          const SizedBox(width: 4),
          Expanded(
            child: Text(_sel != null ? BStr.chosenN(_sel!.length) : pack.title,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: displayStyle(24, color: pc.on)),
          ),
          if (_sel != null || pack.stickers.isNotEmpty)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: pc.on),
              onPressed: () => setState(() {
                final sel = _sel;
                if (sel == null) {
                  _sel = {};
                } else if (sel.length == pack.stickers.length) {
                  sel.clear();
                } else {
                  sel.addAll(pack.stickers);
                }
              }),
              child: Text(_sel == null
                  ? BStr.select
                  : _sel!.length == pack.stickers.length
                      ? BStr.none
                      : BStr.all),
            ),
        ]),
      );

  Widget _meta(PackColor pc) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(BStr.countOf30(pack.stickers.length, pack.animated),
                style: TextStyle(fontSize: 15, color: pc.on)),
          ),
          Flexible(
            child: Text(WaStatus.instance.isAdded(pack) ? BStr.inWhatsAppCap : BStr.notInWhatsApp,
                textAlign: TextAlign.end,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: pc.on)),
          ),
        ],
      );

  Widget _grid(PackColor pc) => LayoutBuilder(builder: (context, box) {
        final cols = box.maxWidth < 560 ? 4 : (box.maxWidth / 130).floor();
        final size = (box.maxWidth - 10 * (cols - 1)) / cols;
        return GridView.count(
          crossAxisCount: cols,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          clipBehavior: Clip.none,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final (i, s) in pack.stickers.indexed)
              StickerCell(
                key: ValueKey(s.source),
                label: BStr.stickerN(i + 1),
                selected: _sel?.contains(s),
                onTap: () => _sel != null ? _toggle(s) : _open(s),
                onLongPress: () => _toggle(s),
                child: Stack(fit: StackFit.expand, children: [
                  StickerThumb(s, size: size - 8),
                  Positioned(right: -2, bottom: -2, child: SoundBadge(s, size: 24)),
                ]),
              ),
            if (_sel == null && pack.stickers.length < maxStickersPerPack) AddCell(onTap: _add, color: pc.on),
          ],
        );
      });

  Widget _tools() {
    final clip = StickerClipboard.instance;
    final any = pack.stickers.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(BStr.wholePack, style: displayStyle(19, weight: FontWeight.w700, color: BColors.of(context).ink)),
        const SizedBox(height: 10),
        TileGrid(columns: 4, tiles: [
          ToolTile(BIcons.pencil, BStr.nameAndIcon, onTap: () => _run((_) => showPackDetails(context, pack))),
          ToolTile(BIcons.share, BStr.share, onTap: any ? () => _run((_) => exportPack(pack)) : null),
          ToolTile(BIcons.copy, BStr.copyAll, onTap: any ? () => _copy(pack.stickers, cut: false) : null),
          ToolTile(BIcons.clipboard, clip.isEmpty ? BStr.paste : BStr.pasteN(clip.length),
              onTap: clip.isEmpty ? null : _paste),
          ToolTile(BIcons.folderPlus, BStr.copyTo, onTap: any ? () => _transferAll(move: false) : null),
          ToolTile(BIcons.folderSymlink, BStr.moveTo, onTap: any ? () => _transferAll(move: true) : null),
          ToolTile(BIcons.copyPlus, BStr.duplicate, onTap: _duplicate),
          ToolTile(BIcons.trash, BStr.delete, danger: true, onTap: _deletePack),
        ]),
      ]),
    );
  }

  Widget _whatsAppButton() {
    final n = pack.stickers.length;
    if (n < 3) return BigButton(BStr.missingForWa(3 - n));
    return BigButton(
      WaStatus.instance.isAdded(pack) ? BStr.updateWa : BStr.addToWa,
      icon: BIcons.brandWhatsapp,
      onTap: _sendToWhatsApp,
    );
  }

  Widget _selectionBar() {
    final on = _sel!.isNotEmpty;
    List<Sticker> chosen() => [for (final s in pack.stickers) if (_sel!.contains(s)) s];
    return TileGrid(columns: 5, tiles: [
      ToolTile(BIcons.copy, BStr.copy, onTap: on ? () => _copy(chosen(), cut: false) : null),
      ToolTile(BIcons.cut, BStr.cut, onTap: on ? () => _copy(chosen(), cut: true) : null),
      ToolTile(BIcons.folderPlus, BStr.copyTo, onTap: on ? () => _transferSelected(move: false) : null),
      ToolTile(BIcons.folderSymlink, BStr.moveTo, onTap: on ? () => _transferSelected(move: true) : null),
      ToolTile(BIcons.trash, BStr.delete, danger: true, onTap: on ? _deleteSelected : null),
    ]);
  }
}
