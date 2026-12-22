// BenitoSticker: editor unico. Ritaglio, rotazione, sfondo, durata, testo, disegno ed
// emoji nella stessa schermata, per sticker nuovi, sticker già salvati e icone.
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stickers/benito/audio/sound_files.dart';
import 'package:stickers/benito/audio/sound_page.dart';
import 'package:stickers/benito/pack_importer.dart';
import 'package:stickers/benito/strings.dart';
import 'package:stickers/benito/ui/editor_media.dart';
import 'package:stickers/benito/ui/editor_model.dart';
import 'package:stickers/benito/ui/editor_panels.dart';
import 'package:stickers/benito/ui/icons.dart';
import 'package:stickers/benito/ui/pack_page.dart';
import 'package:stickers/benito/ui/pack_sheets.dart';
import 'package:stickers/benito/ui/theme.dart';
import 'package:stickers/benito/ui/undo.dart';
import 'package:stickers/benito/ui/widgets.dart';
import 'package:stickers/benito/webp_codec.dart';
import 'package:stickers/src/constants.dart';
import 'package:stickers/src/data/load_store.dart';
import 'package:stickers/src/data/sticker.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/dialogs/confirm_leave_dialog.dart';
import 'package:stickers/src/dialogs/eyedropper_dialog.dart';
import 'package:stickers/src/globals.dart';
import 'package:video_player/video_player.dart';

const _channel = MethodChannel('it.andrelp99.benito/main');

/// Sticker nuovo da una foto, un'animazione o un video. Restituisce il pacchetto in cui è finito.
Future<StickerPack?> openNewStickerEditor(BuildContext context, String path,
        {required bool video, StickerPack? pack}) =>
    Navigator.of(context).push<StickerPack>(
        MaterialPageRoute(builder: (_) => EditorPage(path: path, video: video, pack: pack)));

/// Sticker già salvato.
Future<void> openStickerEditor(BuildContext context, StickerPack pack, Sticker sticker) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => EditorPage(path: sticker.source, pack: pack, existing: sticker)));

/// Icona di [pack] ricavata da una foto.
Future<void> openTrayEditor(BuildContext context, StickerPack pack, String path) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => EditorPage(path: path, pack: pack, tray: true)));

enum EditorTool { crop, trim, text, draw, emoji }

class EditorPage extends StatefulWidget {
  final String path;
  final bool video;
  final bool tray;
  final StickerPack? pack;
  final Sticker? existing;

  const EditorPage(
      {super.key, required this.path, this.video = false, this.tray = false, this.pack, this.existing});

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  EditorState _state = const EditorState();
  final _past = <EditorState>[], _future = <EditorState>[];
  String? _lastStep;

  LoadedImage? _media, _cutout;
  VideoPlayerController? _player;
  final _frame = ValueNotifier(0);
  Timer? _frameTimer;
  Size? _size;
  String? _error;

  EditorTool? _tool;
  final _stageKey = GlobalKey(), _panelKey = GlobalKey();
  bool _busyBg = false, _saving = false, _closing = false;
  double _progress = 0;

  StickerPack? _dest;
  late String _emojis = widget.existing?.emojis.join() ?? '❤';
  late final _emojiField = TextEditingController(text: _emojis);

  // Testo e disegno
  int? _textId;
  int _nextId = 1;
  final _textField = TextEditingController();
  TextItem _textStyle = const TextItem(id: 0);
  Color _brush = Colors.white;
  double _brushWidth = 18;

  // Ritaglio
  double? _ratio;
  bool _free = false;
  int? _corner;

  // Durata, in millisecondi
  double _from = 0, _to = 0, _total = 0;
  bool _seeking = false;

  bool get _isVideo => widget.video;

  bool get _animated => _isVideo || (_media?.animated ?? false);

  bool get _ready => _size != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _frameTimer?.cancel();
    _player?.dispose();
    _media?.dispose();
    _cutout?.dispose();
    _frame.dispose();
    _emojiField.dispose();
    _textField.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      if (_isVideo) {
        final player = _player = VideoPlayerController.file(File(widget.path),
            viewType: VideoViewType.textureView, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
        await player.initialize();
        if (!mounted) return;
        _total = max(1, player.value.duration.inMilliseconds.toDouble());
        _to = min(_total, maxAnimationMs.toDouble());
        _size = player.value.size;
        player
          ..setVolume(0)
          ..setLooping(true)
          ..addListener(_onPlayer)
          ..play();
        unawaited(VideoExport.prepare());
      } else {
        // In un pacchetto di sticker fissi (e come icona) di una GIF si usa il primo fotogramma
        final still = widget.tray || (widget.pack != null && !widget.pack!.animated);
        final media = await loadImage(await File(widget.path).readAsBytes(), onlyFirst: still);
        if (!mounted) return media.dispose();
        _media = media;
        _size = media.size;
        if (media.animated) _nextFrame();
      }
      _dest = await _defaultPack();
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('BenitoSticker: editor, file non aperto ($e)');
      if (mounted) setState(() => _error = BStr.loadFailed);
    }
  }

  void _nextFrame() {
    final m = _media!;
    _frameTimer = Timer(Duration(milliseconds: max(16, m.durations[_frame.value])), () {
      _frame.value = (_frame.value + 1) % m.frames.length;
      _nextFrame();
    });
  }

  void _onPlayer() {
    final player = _player!;
    if (_seeking || !player.value.isInitialized) return;
    final at = player.value.position.inMilliseconds;
    if (at > _to + 40 || at < _from - 300) _seek(_from);
  }

  Future<void> _seek(double ms) async {
    if (_seeking) return;
    _seeking = true;
    await _player!.seekTo(Duration(milliseconds: ms.round()));
    await Future<void>.delayed(const Duration(milliseconds: 90));
    _seeking = false;
  }

  // ---- Destinazione -------------------------------------------------------

  static String _lastKey(bool animated) => 'benito_last_pack_${animated ? 'animated' : 'static'}';

  /// Il pacchetto da cui si arriva, se va bene; altrimenti l'ultimo usato, poi il primo con posto.
  Future<StickerPack?> _defaultPack() async {
    if (widget.tray) return widget.pack;
    bool fits(StickerPack? p) =>
        p != null && p.animated == _animated && (p.stickers.length < maxStickersPerPack || widget.existing != null);
    if (widget.existing != null) return widget.pack;
    if (fits(widget.pack)) return widget.pack;
    final last = (await SharedPreferences.getInstance()).getString(_lastKey(_animated));
    final room = packs.where(fits);
    return room.where((p) => p.id == last).firstOrNull ?? room.firstOrNull;
  }

  Future<void> _chooseDest() async {
    final p = await pickPack(context, BStr.saveIn,
        animated: widget.existing != null ? widget.pack!.animated : _animated, allowFull: false);
    if (p != null && mounted) setState(() => _dest = p);
  }

  // ---- Modifiche e "Annulla" ----------------------------------------------

  /// Applica [next]. Le modifiche con lo stesso [step] di fila (un trascinamento, un
  /// cursore, una parola scritta) contano come una sola per "Annulla".
  void _change(EditorState next, {String? step}) {
    setState(() {
      if (step == null || step != _lastStep) {
        _past.add(_state);
        _future.clear();
      }
      _lastStep = step;
      _state = next;
    });
  }

  void _travel(List<EditorState> from, List<EditorState> to) {
    if (from.isEmpty) return;
    setState(() {
      to.add(_state);
      _state = from.removeLast();
      _lastStep = null;
      _free = _state.crop != wholeImage;
      _ratio = null;
      _syncTextField();
    });
  }

  TextItem? get _text => _state.items.whereType<TextItem>().where((t) => t.id == _textId).firstOrNull;

  void _syncTextField() {
    final t = _text;
    if (t == null) _textId = null;
    if (_textField.text != (t?.text ?? '')) _textField.text = t?.text ?? '';
  }

  void _selectText(TextItem t) => setState(() {
        _textId = t.id;
        _textStyle = t;
        _syncTextField();
      });

  void _editText(TextItem Function(TextItem) edit, String step) {
    _textStyle = edit(_textStyle);
    final t = _text;
    if (t == null) {
      setState(() {});
    } else {
      _change(_state.replaceText(edit(t)), step: '$step${t.id}');
    }
  }

  void _typeText(String value) {
    if (_text != null) return _editText((t) => t.copyWith(text: value), 'write');
    if (value.isEmpty) return;
    final id = _nextId++;
    // Una scritta dopo l'altra: ognuna parte un po' più su, così non si coprono
    final others = _state.items.whereType<TextItem>().length;
    final t = TextItem(
      id: id,
      text: value,
      font: _textStyle.font,
      color: _textStyle.color,
      size: _textStyle.size,
      outline: _textStyle.outline,
      outlineWidth: _textStyle.outlineWidth,
      center: Offset(256, 420.0 - 110 * (others % 4)),
    );
    _textId = id;
    _change(_state.copyWith(items: [..._state.items, t]), step: 'write$id');
  }

  void _anotherText() => setState(() {
        _textId = null;
        _textField.clear();
        _lastStep = null;
      });

  void _removeText() {
    final id = _textId;
    if (id == null) return;
    _textId = null;
    _textField.clear();
    _change(_state.copyWith(items: [
      for (final i in _state.items)
        if (i is! TextItem || i.id != id) i
    ]));
  }

  Future<Color?> _eyedropper() async {
    final box = _stageKey.currentContext?.findRenderObject();
    if (box is! RenderRepaintBoundary) return null;
    return showDialog<Color>(context: context, builder: (_) => EyedropperDialog(box));
  }

  // ---- Strumenti ----------------------------------------------------------

  void _toggle(EditorTool t) {
    FocusScope.of(context).unfocus();
    setState(() {
      _tool = _tool == t ? null : t;
      _lastStep = null;
      if (_tool == EditorTool.text) {
        final last = _state.items.whereType<TextItem>().lastOrNull;
        if (_text == null && last != null) _selectText(last);
      }
    });
    if (_tool == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _panelKey.currentContext;
      if (ctx != null) {
        // Pannello alto: si parte dall'inizio. Basso: basta che si veda tutto
        final tall = ctx.size!.height > (Scrollable.maybeOf(ctx)?.position.viewportDimension ?? 0) - 100;
        Scrollable.ensureVisible(ctx,
            alignmentPolicy:
                tall ? ScrollPositionAlignmentPolicy.explicit : ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(ctx) ? 0 : 180));
      }
    });
  }

  Future<void> _toggleCutout() async {
    if (_state.cutout) return _change(_state.copyWith(cutout: false));
    if (_cutout == null) {
      setState(() => _busyBg = true);
      try {
        final out = await _channel.invokeMethod<String>('removeBackground', {'path': widget.path});
        if (out != null) _cutout = await loadImage(await File(out).readAsBytes(), onlyFirst: true);
      } on PlatformException catch (e) {
        if (mounted) showToast(ScaffoldMessenger.maybeOf(context), '${BStr.removeBgFailed}\n${e.message ?? ''}');
      } finally {
        if (mounted) setState(() => _busyBg = false);
      }
      if (_cutout == null || !mounted) return;
    }
    _change(_state.copyWith(cutout: true));
  }

  Size get _rotated => _state.turns.isOdd ? _source.flipped : _source;

  Size get _source => _state.cutout ? _cutout!.size : _size!;

  void _setCrop({double? ratio, bool free = false}) {
    _free = free;
    _ratio = ratio;
    if (free) return setState(() {});
    _change(_state.copyWith(crop: ratio == null ? wholeImage : centeredCrop(_rotated, ratio)));
  }

  // ---- Gesti sullo sticker ------------------------------------------------

  TextItem? _grabbed;
  Offset _start = Offset.zero;
  Rect _startCrop = wholeImage;
  int _gesture = 0;
  bool _drawing = false;

  Rect get _full => Placement(_source, _state.turns, wholeImage).dest;

  void _down(ScaleStartDetails d) {
    if (_saving || !_ready) return;
    final p = d.localFocalPoint;
    _gesture++;
    _start = p;
    _drawing = false;
    _grabbed = null;
    if (_tool == EditorTool.crop) {
      final full = _full, c = _state.crop;
      _startCrop = c;
      final corners = [c.topLeft, c.topRight, c.bottomLeft, c.bottomRight]
          .map((o) => Offset(full.left + o.dx * full.width, full.top + o.dy * full.height))
          .toList();
      var best = 0;
      for (var i = 1; i < 4; i++) {
        if ((corners[i] - p).distance < (corners[best] - p).distance) best = i;
      }
      _corner = (corners[best] - p).distance < 80 ? best : null;
    } else if (_tool == EditorTool.draw && d.pointerCount == 1) {
      _drawing = true;
      _change(_state.copyWith(items: [..._state.items, StrokeItem(_brush, _brushWidth, [p])]),
          step: 'draw$_gesture');
    } else {
      final hit = _state.items.whereType<TextItem>().where((t) => EditorState.isVisible(t) && t.hit(p)).lastOrNull;
      // Con lo strumento testo aperto si muove la scritta scelta anche partendo dal vuoto
      _grabbed = hit ?? (_tool == EditorTool.text ? _text : null);
      if (_grabbed != null) _selectText(_grabbed!);
    }
  }

  void _move(ScaleUpdateDetails d) {
    if (_saving || !_ready) return;
    final p = d.localFocalPoint;
    if (_tool == EditorTool.crop) {
      final full = _full;
      final delta = Offset((p.dx - _start.dx) / full.width, (p.dy - _start.dy) / full.height);
      final Rect crop;
      if (_corner == null) {
        crop = moveCrop(_startCrop, delta);
      } else {
        final c = [_startCrop.topLeft, _startCrop.topRight, _startCrop.bottomLeft, _startCrop.bottomRight][_corner!];
        final r = _ratio;
        crop = dragCorner(_startCrop, _corner!, c + delta,
            ratio: r == null ? null : r * _rotated.height / _rotated.width);
        if (r == null) _free = true;
      }
      if (crop != _state.crop) _change(_state.copyWith(crop: crop), step: 'crop$_gesture');
    } else if (_drawing) {
      final stroke = _state.items.lastOrNull;
      if (stroke is StrokeItem) {
        _change(
            _state.copyWith(items: [..._state.items.take(_state.items.length - 1), stroke.add(p)]),
            step: 'draw$_gesture');
      }
    } else if (_grabbed != null) {
      final g = _grabbed!;
      final center = g.center + (p - _start);
      final t = g.copyWith(
        center: Offset(center.dx.clamp(0, canvasSize), center.dy.clamp(0, canvasSize)),
        size: (g.size * d.scale).clamp(textMin, textMax).toDouble(),
        angle: g.angle + d.rotation,
      );
      _textStyle = t;
      _change(_state.replaceText(t), step: 'grab$_gesture');
    }
  }

  // ---- Uscita e salvataggio -----------------------------------------------

  bool get _changedPixels => !_state.untouched;

  bool get _dirty =>
      _changedPixels ||
      (widget.existing != null && _emojis != widget.existing!.emojis.join()) ||
      (widget.existing != null && _dest != widget.pack);

  Future<void> _leave() async {
    if (_saving) return;
    if (_dirty) {
      final ok = await showDialog<bool>(context: context, builder: (_) => const ConfirmLeaveDialog());
      if (ok != true) return;
    }
    _close(null);
  }

  void _close(StickerPack? result) {
    if (!mounted) return;
    setState(() => _closing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(result);
    });
  }

  Future<Uint8List> _export() async {
    void progress(double v) {
      if (mounted) setState(() => _progress = v);
    }

    if (_isVideo) {
      await _player!.pause();
      return VideoExport.run(
        video: widget.path,
        size: _size!,
        start: Duration(milliseconds: _from.round()),
        end: Duration(milliseconds: _to.round()),
        state: _state,
        onProgress: progress,
      );
    }
    if (_animated) return exportFrames(_media!, _state, progress);
    final Uint8List still = await exportStill((_state.cutout ? _cutout! : _media!).frames.first, _state);
    // Uno sticker fermo dentro un pacchetto animato resta valido: due fotogrammi uguali
    if (widget.existing != null && widget.pack!.animated) {
      return (await fitForPack(still, true, mediaCacheDir)).$1;
    }
    return still;
  }

  Future<void> _save() async {
    if (_saving || !_ready) return;
    FocusScope.of(context).unfocus();
    final problem = widget.tray ? null : emojiProblem(context, _emojis);
    if (problem != null) {
      setState(() => _tool = EditorTool.emoji);
      showToast(ScaffoldMessenger.maybeOf(context), problem);
      return;
    }
    if (!widget.tray && _dest == null) {
      final created = await showNewPackSheet(context, animated: _animated);
      if (created == null || !mounted) return;
      setState(() => _dest = created);
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    final existing = widget.existing;
    final emojis = _emojis.characters.toList();
    final dest = _dest!;
    setState(() {
      _saving = true;
      _progress = 0;
      _tool = null;
    });
    try {
      final data =
          existing != null && !_changedPixels ? await File(existing.source).readAsBytes() : await _export();
      if (widget.tray) {
        final temp = await saveTemp(data);
        widget.pack!.setTray(temp.path);
        await temp.delete();
        widget.pack!.onEdit();
        savePacks(packs);
        homeState?.update();
        _close(null);
        return;
      }
      Future<void> Function()? undo;
      Sticker? added;
      if (existing != null && dest == widget.pack) {
        undo = await _replace(existing, data, emojis);
      } else {
        if (dest.stickers.length >= maxStickersPerPack) {
          showToast(messenger, BStr.packFull);
          return;
        }
        final file = await _write(dest, data);
        added = Sticker(file, emojis,
            sound: await copySound(existing?.sound, file.replaceFirst(RegExp(r'\.webp$'), '.opus')));
        dest.stickers.add(added);
      }
      dest.onEdit();
      savePacks(packs);
      homeState?.update();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastKey(dest.animated), dest.id);
      if (_isVideo && added != null) await _offerSound(dest, added);
      showToast(messenger, BStr.savedIn(dest.title), onUndo: undo);
      _close(dest);
    } on StickerTooBig {
      showToast(messenger, BStr.tooBig);
    } catch (e) {
      debugPrint('BenitoSticker: salvataggio non riuscito ($e)');
      showToast(messenger, '${BStr.saveFailed}. $e');
    } finally {
      if (mounted) setState(() => _saving = false);
      if (_isVideo && mounted && !_closing) unawaited(_player!.play());
    }
  }

  /// Il video aveva un audio? Si può tenere nello sticker, che a questo punto è già salvato.
  Future<void> _offerSound(StickerPack pack, Sticker sticker) async {
    if (!mounted) return;
    try {
      await offerVideoSound(context, pack, sticker,
          video: widget.path, startMs: _from.round(), endMs: _to.round());
    } catch (e) {
      debugPrint('BenitoSticker: audio del video non proposto ($e)');
    }
  }

  Future<void> _openSound() async {
    await openSoundPage(context, widget.pack!, widget.existing!);
    if (mounted) setState(() {});
  }

  static Sticker _clone(Sticker s, String source, List<String> emojis) =>
      Sticker.fromJson(s.toJson()..['source'] = source)..emojis = emojis;

  static Future<String> _write(StickerPack pack, Uint8List data) async {
    await Directory('$packsDir/${pack.id}').create(recursive: true);
    final file = File('$packsDir/${pack.id}/sticker_${DateTime.now().microsecondsSinceEpoch}.webp');
    await file.writeAsBytes(data, flush: true);
    return file.path;
  }

  /// Mette la nuova versione al posto della vecchia; "Annulla" rimette la vecchia.
  Future<Future<void> Function()?> _replace(Sticker old, Uint8List data, List<String> emojis) async {
    final pack = widget.pack!;
    final at = pack.stickers.indexOf(old);
    if (at < 0) throw StateError(BStr.saveFailed);
    final undo = await UndoPoint.capture([pack]);
    if (!_changedPixels) {
      pack.stickers[at] = _clone(old, old.source, emojis);
    } else {
      pack.stickers[at] = _clone(old, await _write(pack, data), emojis);
      final f = File(old.source);
      if (f.existsSync()) await f.delete();
    }
    return undo.restore;
  }

  Future<void> _transfer({required bool move}) async {
    final pack = widget.pack!;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final to = await pickPack(context, move ? BStr.moveToTitle : BStr.copyToTitle,
        animated: pack.animated, exclude: move ? pack : null);
    if (to == null) return;
    try {
      await transferStickers(messenger, pack, [widget.existing!], to, move: move);
      if (move) _close(null);
    } catch (e) {
      showToast(messenger, '$e');
    }
  }

  Future<void> _delete() async {
    await deleteStickers(ScaffoldMessenger.maybeOf(context), widget.pack!, [widget.existing!]);
    _close(null);
  }

  // ---- Aspetto ------------------------------------------------------------

  PackColor get _tint => _dest != null ? PackColors.of(_dest!) : PackColors.palette.first;

  @override
  Widget build(BuildContext context) {
    final pc = _tint;
    return PopScope(
      canPop: _closing || !_dirty && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: pc.on == Colors.white ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: Scaffold(
          body: LayoutBuilder(builder: (context, box) {
            final wide = box.maxWidth > box.maxHeight && box.maxWidth >= 600;
            final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
            final stage = wide
                ? min(box.maxHeight - 90, box.maxWidth * .5)
                : min(min(box.maxWidth - 32, 420.0), box.maxHeight * (keyboard ? .4 : .5));
            final top = ColoredBox(
              color: pc.color,
              child: SafeArea(
                bottom: false,
                right: !wide,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  _head(pc),
                  if (wide) const Spacer(),
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, keyboard ? 8 : 20),
                    child: _stage(max(120, stage), pc),
                  ),
                  if (wide) const Spacer(),
                ]),
              ),
            );
            final tools = ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [if (_ready) _tools(pc)],
            );
            return wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SizedBox(width: stage + 32, child: top),
                    Expanded(child: SafeArea(left: false, bottom: false, child: tools)),
                  ])
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    top,
                    Expanded(child: tools),
                  ]);
          }),
          bottomNavigationBar: FootBar(child: _saving ? _savingBar() : _foot(pc)),
        ),
      ),
    );
  }

  Widget _head(PackColor pc) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 8, 0),
        child: Row(children: [
          BIconButton(BIcons.arrowLeft, BStr.back, color: pc.on, onTap: _saving ? null : _leave),
          const SizedBox(width: 4),
          Expanded(
            child: Text(widget.tray ? BStr.packIcon : (widget.existing == null ? BStr.newSticker : BStr.sticker),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: displayStyle(24, color: pc.on)),
          ),
          BIconButton(BIcons.arrowBackUp, BStr.undoEdit,
              color: pc.on, onTap: _past.isEmpty || _saving ? null : () => _travel(_past, _future)),
          BIconButton(BIcons.arrowForwardUp, BStr.redoEdit,
              color: pc.on, onTap: _future.isEmpty || _saving ? null : () => _travel(_future, _past)),
        ]),
      );

  Widget _stage(double side, PackColor pc) {
    final cropping = _tool == EditorTool.crop;
    final shown = cropping ? _state.copyWith(crop: wholeImage) : _state;
    return SizedBox.square(
      dimension: side,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: RepaintBoundary(
          key: _stageKey,
          child: CustomPaint(
            painter: const BenitoChecker(),
            child: _error != null
                ? Center(child: Text(_error!, style: const TextStyle(color: benitoDark, fontSize: 16)))
                : !_ready
                    ? const Center(child: CircularProgressIndicator(color: benitoDark))
                    : FittedBox(
                        child: SizedBox.square(
                          dimension: canvasSize,
                          child: Semantics(
                            label: BStr.sticker,
                            image: true,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onScaleStart: _down,
                              onScaleUpdate: _move,
                              onScaleEnd: (_) => _lastStep = null,
                              onTapUp: _tap,
                              child: Stack(fit: StackFit.expand, children: [
                                if (_isVideo) _videoLayer(shown),
                                CustomPaint(
                                  painter: _StagePainter(
                                    frames: _isVideo ? null : (_state.cutout ? _cutout! : _media!),
                                    frame: _frame,
                                    source: _source,
                                    state: shown,
                                    showItems: !cropping,
                                    crop: cropping ? _state.crop : null,
                                  ),
                                ),
                              ]),
                            ),
                          ),
                        ),
                      ),
          ),
        ),
      ),
    );
  }

  /// Un tocco: con il pennello lascia un punto, altrimenti apre la scritta toccata.
  void _tap(TapUpDetails d) {
    if (_saving) return;
    if (_tool == EditorTool.draw) {
      return _change(
          _state.copyWith(items: [..._state.items, StrokeItem(_brush, _brushWidth, [d.localPosition])]));
    }
    if (_tool == EditorTool.crop) return;
    final hit = _state.items
        .whereType<TextItem>()
        .where((t) => EditorState.isVisible(t) && t.hit(d.localPosition))
        .lastOrNull;
    if (hit == null) return;
    _selectText(hit);
    if (_tool != EditorTool.text) _toggle(EditorTool.text);
  }

  Widget _videoLayer(EditorState shown) {
    final place = Placement(_size!, shown.turns, shown.crop);
    return ClipRect(
      clipper: _RectClipper(place.dest),
      child: OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: 0,
        minHeight: 0,
        maxWidth: double.infinity,
        maxHeight: double.infinity,
        child: Transform(
          transform: place.matrix,
          child: SizedBox.fromSize(size: _size, child: VideoPlayer(_player!)),
        ),
      ),
    );
  }

  Widget _tools(PackColor pc) {
    final still = !_animated;
    final existing = widget.existing != null;
    final tiles = <Widget>[];
    int? open;

    void tool(EditorTool t, IconData icon, String label, {bool active = false}) {
      if (_tool == t) open = tiles.length;
      tiles.add(ToolTile(icon, label,
          tint: pc, open: _tool == t, active: active, onTap: _saving ? null : () => _toggle(t)));
    }

    void action(IconData icon, String label, VoidCallback run,
            {bool active = false, bool busy = false, bool danger = false}) =>
        tiles.add(ToolTile(icon, label,
            tint: pc, active: active, busy: busy, danger: danger, onTap: _saving || busy ? null : run));

    tool(EditorTool.crop, BIcons.crop, BStr.crop, active: _state.crop != wholeImage);
    action(BIcons.rotateClockwise, BStr.rotate, () {
      _free = _state.crop != wholeImage;
      _ratio = null;
      _change(_state.rotated());
    }, active: _state.turns != 0);
    if (_isVideo) tool(EditorTool.trim, BIcons.scissors, BStr.duration);
    if (still) {
      action(BIcons.background, BStr.cutout, _toggleCutout, active: _state.cutout, busy: _busyBg);
    }
    tool(EditorTool.text, BIcons.typography, BStr.text,
        active: _state.items.whereType<TextItem>().any(EditorState.isVisible));
    tool(EditorTool.draw, BIcons.pencil, BStr.draw, active: _state.items.any((i) => i is StrokeItem));
    if (!widget.tray) tool(EditorTool.emoji, BIcons.moodSmile, BStr.emoji);
    if (existing) {
      action(BIcons.volume, BStr.sound, _openSound, active: widget.existing!.sound != null);
      action(BIcons.folderPlus, BStr.copyTo, () => _transfer(move: false));
      action(BIcons.folderSymlink, BStr.moveTo, () => _transfer(move: true));
      action(BIcons.trash, BStr.delete, _delete, danger: true);
    }
    return TileGrid(
      columns: 3,
      tiles: tiles,
      openIndex: open,
      panel: _tool == null
          ? null
          : EditorPanel(key: _panelKey, child: _panel(_tool!)),
    );
  }

  Widget _panel(EditorTool tool) => switch (tool) {
        EditorTool.crop => CropPanel(
            whole: _state.crop == wholeImage && !_free,
            free: _free && _ratio == null,
            ratio: _ratio,
            onWhole: () => _setCrop(),
            onFree: () => _setCrop(free: true),
            onRatio: (r) => _setCrop(ratio: r),
          ),
        EditorTool.trim => TrimPanel(
            from: _from,
            to: _to,
            total: _total,
            onChanged: (from, to, at) {
              setState(() {
                _from = from;
                _to = to;
              });
              _seek(at);
            },
          ),
        EditorTool.text => TextPanel(
            controller: _textField,
            item: _text,
            style: _text ?? _textStyle,
            onWrite: _typeText,
            onEdit: _editText,
            onAnother: _anotherText,
            onRemove: _removeText,
            pickColor: _eyedropper,
          ),
        EditorTool.draw => DrawPanel(
            color: _brush,
            width: _brushWidth,
            onColor: (c) => setState(() => _brush = c),
            onWidth: (w) => setState(() => _brushWidth = w),
            pickColor: _eyedropper,
          ),
        EditorTool.emoji => EmojiPanel(
            controller: _emojiField,
            onChanged: (v) => setState(() => _emojis = v),
          ),
      };

  Widget _foot(PackColor pc) {
    if (widget.tray) return BigButton(BStr.save, onTap: _ready ? _save : null);
    final c = BColors.of(context);
    final name = _dest?.title ?? BStr.newPack;
    return Row(children: [
      Expanded(
        child: Semantics(
          button: true,
          label: '${BStr.saveIn} $name',
          excludeSemantics: true,
          child: Material(
            color: c.soft,
            borderRadius: BorderRadius.circular(15),
            child: InkWell(
              borderRadius: BorderRadius.circular(15),
              onTap: _ready ? _chooseDest : null,
              child: Container(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(color: pc.color, borderRadius: BorderRadius.circular(6)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  ),
                  const Icon(BIcons.chevronDown, size: 20),
                ]),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: 10),
      BigButton(BStr.save, onTap: _ready ? _save : null),
    ]);
  }

  Widget _savingBar() => Semantics(
        liveRegion: true,
        child: SizedBox(
          height: 56,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(BStr.saving, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(minHeight: 6, value: _animated && _progress > 0 ? _progress : null),
            ),
          ]),
        ),
      );
}

class _RectClipper extends CustomClipper<Rect> {
  final Rect rect;

  _RectClipper(this.rect);

  @override
  Rect getClip(Size size) => rect;

  @override
  bool shouldReclip(_RectClipper old) => old.rect != rect;
}

class _StagePainter extends CustomPainter {
  final LoadedImage? frames;
  final ValueNotifier<int> frame;
  final Size source;
  final EditorState state;
  final bool showItems;
  final Rect? crop;

  _StagePainter({
    required this.frames,
    required this.frame,
    required this.source,
    required this.state,
    required this.showItems,
    required this.crop,
  }) : super(repaint: frame);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final f = frames;
    if (f != null) {
      final ui.Image image = f.frames[frame.value % f.frames.length];
      paintSource(
          canvas,
          image,
          Placement(Size(image.width.toDouble(), image.height.toDouble()), state.turns, state.crop));
    }
    if (showItems) paintItems(canvas, state.items);
    if (crop != null) _paintCrop(canvas, size);
  }

  void _paintCrop(Canvas canvas, Size size) {
    // Durante il ritaglio l'immagine è mostrata intera: stessa cornice usata dai gesti
    final full = Placement(source, state.turns, wholeImage).dest;
    final r = Rect.fromLTRB(full.left + crop!.left * full.width, full.top + crop!.top * full.height,
        full.left + crop!.right * full.width, full.top + crop!.bottom * full.height);
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRect(r),
      Paint()..color = const Color(0x99131316),
    );
    canvas.drawRect(
        r.deflate(2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = Colors.white);
    for (final p in [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
      final o = Offset(p.dx.clamp(18, size.width - 18), p.dy.clamp(18, size.height - 18));
      canvas
        ..drawCircle(o, 18, Paint()..color = benitoDark)
        ..drawCircle(o, 13, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_StagePainter old) => true;
}
