// BenitoSticker: schermata "Da WhatsApp". Sceglie, scarta e mette nei pacchetti gli sticker
// passati nelle chat, e prepara la copia per il PC.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:stickers/benito/raccolta/copia_pc.dart';
import 'package:stickers/benito/raccolta/raccolta.dart';
import 'package:stickers/benito/raccolta/testi.dart';
import 'package:stickers/benito/strings.dart';
import 'package:stickers/benito/ui/icons.dart';
import 'package:stickers/benito/ui/theme.dart';
import 'package:stickers/benito/ui/widgets.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/globals.dart';

const _green = PackColor(Color(0xFF5FD38D));

enum _Filter { todo, saved, duplicates, animated, discarded, packed }

class RaccoltaPage extends StatefulWidget {
  final Raccolta raccolta;

  /// Fa scegliere di nuovo la cartella anche se ce n'è già una.
  final bool forcePick;

  const RaccoltaPage({super.key, required this.raccolta, this.forcePick = false});

  @override
  State<RaccoltaPage> createState() => _RaccoltaPageState();
}

class _RaccoltaPageState extends State<RaccoltaPage> {
  final Set<String> _selected = {};
  _Filter _filter = _Filter.todo;

  /// Null finché non si sa.
  bool? _folder, _savedFolder;
  bool _failed = false;

  /// Vero mentre converte per un pacchetto o prepara lo zip.
  bool _working = false;

  Raccolta get _r => widget.raccolta;

  @override
  void initState() {
    super.initState();
    _r.addListener(_changed);
    unawaited(_start());
  }

  @override
  void dispose() {
    _r.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _start() async {
    try {
      await _r.load();
      final folder = !widget.forcePick && await _r.folderReady();
      final saved = await _r.folderReady(saved: true);
      if (!mounted) return;
      setState(() {
        _folder = folder;
        _savedFolder = saved;
      });
      if (folder) await _sync();
    } catch (e) {
      debugPrint('BenitoSticker: raccolta non aperta: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _sync() async {
    setState(() => _failed = false);
    try {
      final unread = await _r.sync();
      if (!mounted) return;
      if (unread > 0) _toast(RStr.unread(unread));
      unawaited(_r.findDuplicates());
    } catch (e) {
      debugPrint('BenitoSticker: cartella WhatsApp non letta: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _pick({bool saved = false}) async {
    if (!await _r.pickFolder(saved: saved) || !mounted) return;
    if (saved) {
      await _r.refreshSaved();
      if (mounted) setState(() => _savedFolder = true);
    } else {
      setState(() => _folder = true);
      await _sync();
    }
  }

  List<CollectedSticker> _of(_Filter f) => switch (f) {
        _Filter.todo => _r.todo,
        _Filter.saved => _r.saved,
        _Filter.duplicates => _r.duplicates,
        _Filter.animated => _r.animated,
        _Filter.discarded => _r.discarded,
        _Filter.packed => _r.packed,
      };

  static String _name(_Filter f) => switch (f) {
        _Filter.todo => RStr.todo,
        _Filter.saved => RStr.saved,
        _Filter.duplicates => RStr.duplicates,
        _Filter.animated => RStr.animated,
        _Filter.discarded => RStr.discarded,
        _Filter.packed => RStr.packed,
      };

  void _toast(String text, {VoidCallback? undo}) => showToast(
        ScaffoldMessenger.maybeOf(context),
        text,
        onUndo: undo == null ? null : () async => undo(),
      );

  // --- Azioni ---

  void _discard(List<CollectedSticker> stickers) {
    final undo = _r.setState(stickers, StickerState.discarded);
    setState(_selected.clear);
    _toast(RStr.discardedN(stickers.length), undo: undo);
  }

  void _recover(List<CollectedSticker> stickers) {
    final undo = _r.setState(stickers, StickerState.todo);
    setState(_selected.clear);
    _toast(RStr.recoveredN(stickers.length), undo: undo);
  }

  Future<void> _put(List<CollectedSticker> stickers) async {
    final choice = await showBSheet<Object>(context, RStr.putIn, (_) => const _PackChoice());
    if (choice == null || !mounted) return;
    setState(() => _working = true);
    try {
      final result = await _r.putInPack(
        stickers,
        target: choice is StickerPack ? choice : null,
        newTitle: choice is String ? choice : null,
      );
      if (!mounted) return;
      setState(_selected.clear);
      _toast(
        [
          if (result.added > 0) RStr.putDone(result.added, result.packTitles),
          if (result.failed > 0) RStr.notConverted(result.failed),
        ].join('. '),
        undo: result.added > 0 ? result.undo : null,
      );
    } catch (e) {
      debugPrint('BenitoSticker: sticker non messi nel pacchetto: $e');
      if (mounted) _toast(RStr.notConverted(stickers.length));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _pcCopy() async {
    final go = await showBSheet<bool>(
      context,
      RStr.pcTitle,
      (sheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(RStr.pcDesc, style: TextStyle(fontSize: 15, height: 1.4, color: BColors.of(sheet).mut)),
        const SizedBox(height: 16),
        BigButton(RStr.pcShare, icon: BIcons.share, onTap: () => Navigator.pop(sheet, true)),
      ]),
    );
    if (go != true || !mounted) return;
    setState(() => _working = true);
    try {
      final zip = await createPcCopy(_r);
      await SharePlus.instance.share(ShareParams(files: [XFile(zip.path, mimeType: 'application/zip')]));
    } catch (e) {
      debugPrint('BenitoSticker: copia per il PC non riuscita: $e');
      if (mounted) _toast(RStr.pcFailed);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  // --- Aspetto ---

  @override
  Widget build(BuildContext context) {
    final list = _of(_filter);
    final selected = [
      for (final s in list)
        if (_selected.contains(s.sha)) s,
    ];
    return PopScope(
      canPop: selected.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selected.clear);
      },
      child: Scaffold(
        body: Column(children: [
          _header(list, selected.length),
          if (_r.busy || _working)
            LinearProgressIndicator(
              minHeight: 4,
              value: _r.busy && _r.total > 0 ? _r.done / _r.total : null,
              color: BColors.of(context).ink,
              backgroundColor: BColors.of(context).line,
            ),
          Expanded(child: _body(list)),
        ]),
        bottomNavigationBar: _foot(list, selected),
      ),
    );
  }

  Widget _header(List<CollectedSticker> list, int selected) {
    final allChosen = list.isNotEmpty && selected == list.length;
    return Container(
      color: _green.color,
      child: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 8, 10),
            child: Row(children: [
              BIconButton(
                selected > 0 ? BIcons.x : BIcons.arrowLeft,
                selected > 0 ? BStr.cancel : BStr.back,
                color: _green.on,
                onTap: () => Navigator.maybePop(context),
              ),
              Expanded(
                child: Text(selected > 0 ? BStr.chosenN(selected) : RStr.title,
                    style: displayStyle(24, color: _green.on)),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: _green.on),
                onPressed: list.isEmpty || _working
                    ? null
                    : () => setState(() {
                          _selected.clear();
                          if (!allChosen) _selected.addAll([for (final s in list) s.sha]);
                        }),
                child: Text(allChosen ? BStr.none : BStr.all),
              ),
            ]),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 10, 12),
            child: Row(children: [
              for (final f in _Filter.values)
                _Chip(
                  f == _Filter.saved && _savedFolder != true ? _name(f) : '${_name(f)} ${_of(f).length}',
                  selected: f == _filter,
                  onTap: () => setState(() {
                    _filter = f;
                    _selected.clear();
                  }),
                ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _body(List<CollectedSticker> list) {
    if (_failed) return _Ask(RStr.readFailed, '', RStr.tryAgain, _start);
    if (_folder == null) return const SizedBox();
    if (_folder == false && _r.todo.isEmpty) return _Ask(RStr.folderAsk, RStr.folderPath, RStr.chooseFolder, _pick);
    if (_filter == _Filter.saved && _savedFolder != true) {
      return _Ask(RStr.savedAsk, RStr.savedPath, RStr.chooseFolder, () => _pick(saved: true));
    }
    final mut = TextStyle(fontSize: 14, height: 1.4, color: BColors.of(context).mut);
    if (list.isEmpty) {
      final text = _r.busy
          ? RStr.copying(_r.done, _r.total)
          : switch (_filter) {
              _Filter.todo => RStr.todoEmpty,
              _Filter.saved => RStr.savedEmpty,
              _Filter.duplicates => _r.searching ? RStr.duplicatesSearching : RStr.duplicatesEmpty,
              _Filter.animated => RStr.animatedEmpty,
              _Filter.discarded => RStr.discardedEmpty,
              _Filter.packed => RStr.packedEmpty,
            };
      return Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 32, 16, 0),
          child: Text(text, style: mut.copyWith(fontSize: 16)),
        ),
      );
    }
    final hint = _r.busy
        ? RStr.copying(_r.done, _r.total)
        : _working
            ? RStr.preparing
            : switch (_filter) {
                _Filter.saved => RStr.savedHint,
                _Filter.duplicates => RStr.duplicatesHint,
                _Filter.discarded => RStr.discardedHint,
                _ => null,
              };
    return CustomScrollView(
      key: PageStorageKey(_filter),
      slivers: [
        if (hint != null)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            sliver: SliverToBoxAdapter(child: Text(hint, style: mut)),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 104,
              mainAxisSpacing: 14,
              crossAxisSpacing: 12,
            ),
            itemCount: list.length,
            itemBuilder: (_, i) => _cell(list[i], i),
          ),
        ),
      ],
    );
  }

  Widget _cell(CollectedSticker s, int i) {
    final chosen = _selected.contains(s.sha);
    return StickerCell(
      key: ValueKey(s.sha),
      label: '${BStr.stickerN(i + 1)}${s.info.animated ? ', ${BStr.animatedSuffix}' : ''}',
      selected: chosen,
      onTap: _working ? null : () => setState(() => chosen ? _selected.remove(s.sha) : _selected.add(s.sha)),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: chosen ? BColors.of(context).line : null,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Stack(fit: StackFit.expand, children: [
          Image.file(
            File(_r.pathOf(s)),
            cacheWidth: (96 * MediaQuery.devicePixelRatioOf(context)).round(),
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => const Icon(BIcons.photo),
          ),
          if (s.info.animated)
            Positioned(
              left: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                decoration: BoxDecoration(color: benitoDark, borderRadius: BorderRadius.circular(6)),
                child: Text(RStr.animatedTag,
                    style: const TextStyle(fontSize: 11, height: 1.1, fontWeight: FontWeight.w600, color: Colors.white)),
              ),
            ),
        ]),
      ),
    );
  }

  Widget? _foot(List<CollectedSticker> list, List<CollectedSticker> selected) {
    if (_folder == null || _failed) return null;
    final Widget child;
    if (selected.isNotEmpty && _filter == _Filter.discarded) {
      child = BigButton(RStr.recover, onTap: _working ? null : () => _recover(selected));
    } else if (selected.isNotEmpty) {
      final c = BColors.of(context);
      child = Row(children: [
        Expanded(
          child: BigButton(RStr.putInPack, icon: BIcons.folderPlus, onTap: _working ? null : () => _put(selected)),
        ),
        if (_filter != _Filter.packed) ...[
          const SizedBox(width: 10),
          TextButton(
            style: TextButton.styleFrom(
              backgroundColor: c.soft,
              foregroundColor: c.red,
              minimumSize: const Size(44, 52),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            onPressed: _working ? null : () => _discard(selected),
            child: Text(RStr.discard),
          ),
        ],
      ]);
    } else if (_filter == _Filter.duplicates && list.isNotEmpty) {
      child = BigButton(RStr.discardDuplicates(list.length), onTap: _working ? null : () => _discard(list));
    } else if (_r.todo.isEmpty && packs.isEmpty) {
      return null;
    } else {
      child = BigButton(RStr.pcCopy, icon: BIcons.share, onTap: _working || _r.busy ? null : _pcCopy);
    }
    return FootBar(child: child);
  }
}

/// Pastiglia del filtro, sul verde dell'intestazione.
class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Chip(this.label, {required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Semantics(
          button: true,
          selected: selected,
          child: Material(
            color: selected ? benitoDark : const Color(0x55FFFFFF),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 15),
                alignment: Alignment.center,
                child: Text(label,
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600, color: selected ? Colors.white : benitoDark)),
              ),
            ),
          ),
        ),
      );
}

/// Spiegazione con un solo pulsante: cartella da autorizzare o lettura da ripetere.
class _Ask extends StatelessWidget {
  final String text, detail, button;
  final VoidCallback onTap;

  const _Ask(this.text, this.detail, this.button, this.onTap);

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(16, 32, 16, 24), children: [
        Text(text, style: const TextStyle(fontSize: 17, height: 1.4)),
        if (detail.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(detail, style: TextStyle(fontSize: 14, height: 1.4, color: BColors.of(context).mut)),
        ],
        const SizedBox(height: 24),
        BigButton(button, onTap: onTap),
      ]);
}

/// Foglio "Metti in": restituisce il pacchetto scelto, o il nome di uno nuovo.
class _PackChoice extends StatefulWidget {
  const _PackChoice();

  @override
  State<_PackChoice> createState() => _PackChoiceState();
}

class _PackChoiceState extends State<_PackChoice> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _create() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    final c = BColors.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final p in packs)
        SheetRow(
          BIcons.folderPlus,
          p.title,
          subtitle: BStr.countOf30(p.stickers.length, p.animated),
          tint: PackColors.of(p),
          onTap: () => Navigator.pop(context, p),
        ),
      if (packs.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text(RStr.orNewPack, style: TextStyle(fontSize: 15, color: c.mut)),
        const SizedBox(height: 8),
      ],
      Row(children: [
        Expanded(
          child: TextField(
            controller: _name,
            decoration: InputDecoration(hintText: BStr.packNameHint),
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: (_) => _create(),
          ),
        ),
        const SizedBox(width: 10),
        TextButton(
          style: TextButton.styleFrom(
              backgroundColor: c.soft, minimumSize: const Size(44, 52), padding: const EdgeInsets.symmetric(horizontal: 16)),
          onPressed: _create,
          child: Text(BStr.create),
        ),
      ]),
    ]);
  }
}
