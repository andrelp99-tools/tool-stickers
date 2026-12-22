// BenitoSticker: sceglie, taglia e ascolta l'audio di uno sticker.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stickers/benito/audio/sound_files.dart';
import 'package:stickers/benito/audio/sound_service.dart';
import 'package:stickers/benito/audio/sound_strings.dart';
import 'package:stickers/benito/strings.dart';
import 'package:stickers/benito/ui/icons.dart';
import 'package:stickers/benito/ui/widgets.dart';
import 'package:stickers/src/data/sticker.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:url_launcher/url_launcher.dart';

const _minMs = 300;

/// Apre la schermata audio di [sticker]. true se l'audio è cambiato.
///
/// [input] è un audio o un video già scelto. Per uno sticker nato da un video, passando
/// anche [startMs] ed [endMs] la schermata parte dallo stesso pezzo.
Future<bool> openSoundPage(BuildContext context, StickerPack pack, Sticker sticker,
    {String? input, int startMs = 0, int? endMs}) async {
  if (!await SoundService.supported()) {
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(SStr.oldAndroid)));
    }
    return false;
  }
  if (!context.mounted) return false;
  return await Navigator.of(context).push<bool>(MaterialPageRoute(
          builder: (_) => SoundPage(pack, sticker, input: input, startMs: startMs, endMs: endMs))) ??
      false;
}

/// Da chiamare quando uno sticker nato da un video è salvato: propone lo stesso pezzo di
/// audio. Non fa niente se il video è muto o il telefono è troppo vecchio.
Future<void> offerVideoSound(BuildContext context, StickerPack pack, Sticker sticker,
    {required String video, required int startMs, required int endMs}) async {
  try {
    if (!await SoundService.supported() || await SoundService.duration(video) <= 0) return;
  } on PlatformException {
    return;
  }
  if (context.mounted) await openSoundPage(context, pack, sticker, input: video, startMs: startMs, endMs: endMs);
}

/// Come si prende un audio da YouTube, con il pulsante per aprire YTDLnis.
Future<void> showYouTubeHelp(BuildContext context, {String? link}) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(SStr.ytTitle, style: Theme.of(sheet).textTheme.titleLarge),
              const SizedBox(height: 12),
              Text(SStr.ytSteps, style: Theme.of(sheet).textTheme.bodyLarge),
              const SizedBox(height: 12),
              Text(SStr.ytWhy, style: Theme.of(sheet).textTheme.bodySmall),
              const SizedBox(height: 20),
              BigButton(
                SStr.ytOpen,
                onTap: () async {
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  final opened = await SoundService.openDownloader(link);
                  if (sheet.mounted) Navigator.of(sheet).pop();
                  if (!opened) {
                    messenger?.showSnackBar(SnackBar(
                      content: Text(SStr.ytMissing),
                      action: SnackBarAction(
                        label: SStr.ytGet,
                        onPressed: () => launchUrl(Uri.parse('https://github.com/deniscerri/ytdlnis/releases/latest'),
                            mode: LaunchMode.externalApplication),
                      ),
                    ));
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );

class SoundPage extends StatefulWidget {
  final StickerPack pack;
  final Sticker sticker;
  final String? input;
  final int startMs;
  final int? endMs;

  const SoundPage(this.pack, this.sticker, {super.key, this.input, this.startMs = 0, this.endMs});

  @override
  State<SoundPage> createState() => _SoundPageState();
}

class _SoundPageState extends State<SoundPage> {
  String? _input;
  int _total = 0;
  int _start = 0;
  int _length = 0;
  List<double> _peaks = const [];
  bool _busy = false;
  bool _playing = false;

  /// true se quello mostrato è l'audio già salvato sullo sticker
  bool _saved = false;

  Timer? _recTimer;
  int _recSeconds = 0;
  String? _recPath;

  bool get _recording => _recPath != null;

  @override
  void initState() {
    super.initState();
    SoundService.onPlayEnded(() {
      if (mounted) setState(() => _playing = false);
    });
    final input = widget.input;
    if (input != null) {
      _load(input, start: widget.startMs, end: widget.endMs);
    } else if (widget.sticker.sound != null) {
      _load(widget.sticker.sound!, saved: true);
    }
  }

  @override
  void dispose() {
    _recTimer?.cancel();
    SoundService.onPlayEnded(null);
    SoundService.stopPlay();
    SoundService.stopRecord().then((_) => SoundService.clearTemp());
    super.dispose();
  }

  void _message(String text) {
    if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));
  }

  void _failed(Object e) {
    if (e is PlatformException && e.code == 'NO_AUDIO') {
      _message(SStr.noAudio);
    } else {
      _message('${SStr.failed}: ${e is PlatformException ? e.message : e}');
    }
  }

  Future<void> _load(String path, {int start = 0, int? end, bool saved = false}) async {
    await _stop();
    if (mounted) setState(() => _busy = true);
    try {
      final total = await SoundService.duration(path);
      if (!mounted) return;
      if (total <= 0) throw PlatformException(code: 'NO_AUDIO');
      setState(() {
        _input = path;
        _total = total;
        _start = start.clamp(0, max(0, total - _minMs)).toInt();
        _length = min(min((end ?? total) - _start, total - _start), maxSoundMs);
        _peaks = const [];
        _saved = saved;
        _busy = false;
      });
      // La forma d'onda può arrivare dopo: intanto si può già tagliare e ascoltare
      try {
        final peaks = await SoundService.peaks(path, 120);
        if (mounted && _input == path) setState(() => _peaks = peaks);
      } catch (_) {}
    } catch (e) {
      _failed(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(FileType type) async {
    await _stop();
    try {
      final path = (await FilePicker.platform.pickFiles(type: type))?.files.firstOrNull?.path;
      if (path != null && mounted) await _load(path);
    } catch (e) {
      _failed(e);
    }
  }

  Future<void> _record() async {
    await _stop();
    if (!await SoundService.micPermission()) {
      _message(SStr.micDenied);
      return;
    }
    try {
      final path = SoundService.tempFile('m4a');
      await SoundService.startRecord(path);
      if (!mounted) return;
      setState(() {
        _recPath = path;
        _recSeconds = 0;
      });
      _recTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() => _recSeconds++);
        if (_recSeconds >= maxSoundMs ~/ 1000) _endRecord();
      });
    } catch (e) {
      _failed(e);
    }
  }

  Future<void> _endRecord() async {
    final path = _recPath;
    if (path == null) return;
    _recTimer?.cancel();
    setState(() => _recPath = null);
    if (await SoundService.stopRecord()) {
      await _load(path);
    } else {
      _message(SStr.failed);
    }
  }

  Future<void> _stop() async {
    if (!_playing) return;
    await SoundService.stopPlay();
    if (mounted) setState(() => _playing = false);
  }

  void _select(int start, int length) {
    _stop();
    setState(() {
      _length = length.clamp(min(_minMs, _total), min(maxSoundMs, _total)).toInt();
      _start = start.clamp(0, _total - _length).toInt();
      _saved = false;
    });
  }

  /// Il pezzo scelto, pronto per WhatsApp: si ascolta proprio quello che verrà inviato.
  Future<String> _render() async {
    if (_saved) return _input!;
    final out = SoundService.tempFile('opus');
    await SoundService.convert(_input!, out, _start, _start + _length);
    return out;
  }

  Future<void> _listen() async {
    if (_playing) return _stop();
    setState(() => _busy = true);
    try {
      final path = await _render();
      if (!mounted) return;
      await SoundService.play(path);
      if (mounted) setState(() => _playing = true);
    } catch (e) {
      _failed(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    await _stop();
    if (_saved) {
      if (mounted) Navigator.of(context).pop(false);
      return;
    }
    setState(() => _busy = true);
    try {
      final path = await _render();
      if (!isValidSound(await File(path).readAsBytes())) throw StateError('.opus');
      await setStickerSound(widget.pack, widget.sticker, path);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      _failed(e);
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    await _stop();
    await setStickerSound(widget.pack, widget.sticker, null);
    if (mounted) Navigator.of(context).pop(true);
  }

  static String _clock(int ms) =>
      '${ms ~/ 60000}:${(ms % 60000 ~/ 1000).toString().padLeft(2, '0')},${ms % 1000 ~/ 100}';

  static String _seconds(int ms) => '${(ms / 1000).toStringAsFixed(1).replaceAll('.', ',')} s';

  Widget _source(IconData icon, String label, VoidCallback onTap) =>
      ToolTile(icon, label, onTap: _busy || _recording ? null : onTap);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(SStr.title),
        actions: [
          if (widget.sticker.sound != null)
            IconButton(
              tooltip: SStr.none,
              icon: const Icon(Icons.volume_off),
              onPressed: _busy || _recording ? null : _remove,
            ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  SizedBox(height: 140, child: Image.file(File(widget.sticker.source))),
                  const SizedBox(height: 16),
                  TileGrid(columns: 4, tiles: [
                    _source(BIcons.movie, SStr.fromVideo, () => _pick(FileType.video)),
                    _source(Icons.music_note, SStr.fromFile, () => _pick(FileType.audio)),
                    _source(Icons.mic_none, SStr.fromMic, _record),
                    _source(Icons.smart_display_outlined, SStr.fromYouTube, () => showYouTubeHelp(context)),
                  ]),
                  const SizedBox(height: 16),
                  if (_recording) ...[
                    Text(SStr.recording(_recSeconds), style: text.titleMedium, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(value: _recSeconds * 1000 / maxSoundMs),
                  ] else if (_input != null) ...[
                    Waveform(
                      peaks: _peaks,
                      total: _total,
                      start: _start,
                      length: _length,
                      onStart: (s) => _select(s, _length),
                    ),
                    Row(children: [
                      IconButton(
                        tooltip: SStr.earlier,
                        icon: const Icon(Icons.chevron_left),
                        onPressed: _start > 0 ? () => _select(_start - 100, _length) : null,
                      ),
                      Expanded(child: Text(SStr.start(_clock(_start)), textAlign: TextAlign.center)),
                      IconButton(
                        tooltip: SStr.later,
                        icon: const Icon(Icons.chevron_right),
                        onPressed: _start + _length < _total ? () => _select(_start + 100, _length) : null,
                      ),
                    ]),
                    const SizedBox(height: 8),
                    Text(SStr.length(_seconds(_length))),
                    if (_total > _minMs)
                      Slider(
                        min: _minMs.toDouble(),
                        max: min(maxSoundMs, _total).toDouble(),
                        value: _length.clamp(_minMs, min(maxSoundMs, _total)).toDouble(),
                        label: _seconds(_length),
                        onChanged: _busy ? null : (v) => _select(_start, v.round()),
                      ),
                  ] else
                    Text(_busy ? SStr.reading : SStr.empty, style: text.bodyLarge, textAlign: TextAlign.center),
                ],
              ),
            ),
            if (_busy) const LinearProgressIndicator(),
            FootBar(
              child: _recording
                  ? SizedBox(
                      width: double.infinity, child: BigButton(SStr.stopRecording, icon: Icons.stop, onTap: _endRecord))
                  : _input == null
                      ? SizedBox(
                          width: double.infinity,
                          child: TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(BStr.close)))
                      : Row(children: [
                          SizedBox(
                            height: 52,
                            child: OutlinedButton.icon(
                              onPressed: _busy ? null : _listen,
                              icon: Icon(_playing ? Icons.stop : BIcons.playerPlay),
                              label: Text(_playing ? SStr.stop : SStr.listen),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: BigButton(SStr.save, onTap: _busy ? null : _save)),
                        ]),
            ),
          ],
        ),
      ),
    );
  }
}

/// Forma d'onda di tutto il file con il pezzo scelto in evidenza: si trascina o si tocca.
class Waveform extends StatelessWidget {
  final List<double> peaks;
  final int total;
  final int start;
  final int length;
  final ValueChanged<int> onStart;

  const Waveform({
    super.key,
    required this.peaks,
    required this.total,
    required this.start,
    required this.length,
    required this.onStart,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final scheme = Theme.of(context).colorScheme;
        void center(Offset p) => onStart((p.dx / box.maxWidth * total - length / 2).round());
        return GestureDetector(
          onTapDown: (d) => center(d.localPosition),
          onHorizontalDragUpdate: (d) => center(d.localPosition),
          child: CustomPaint(
            size: Size(box.maxWidth, 88),
            painter: _WavePainter(peaks, start / total, (start + length) / total, scheme.primary, scheme.outlineVariant,
                scheme.primaryContainer),
          ),
        );
      });
}

class _WavePainter extends CustomPainter {
  final List<double> peaks;
  final double from, to;
  final Color on, off, window;

  _WavePainter(this.peaks, this.from, this.to, this.on, this.off, this.window);

  @override
  void paint(Canvas canvas, Size size) {
    // Un pezzo di 10 s in un file lungo sarebbe invisibile: almeno 6 pixel
    final left = from * size.width;
    final width = max(6.0, (to - from) * size.width);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(left, 0, width, size.height), const Radius.circular(8)),
        Paint()..color = window);
    final n = peaks.isEmpty ? 60 : peaks.length;
    final step = size.width / n;
    final paint = Paint()
      ..strokeWidth = step * .6
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < n; i++) {
      final x = (i + .5) * step;
      final h = max(3.0, (peaks.isEmpty ? .08 : peaks[i]) * (size.height - 16));
      paint.color = x >= left && x <= left + width ? on : off;
      canvas.drawLine(Offset(x, (size.height - h) / 2), Offset(x, (size.height + h) / 2), paint);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.peaks != peaks || old.from != from || old.to != to || old.on != on || old.window != window;
}
