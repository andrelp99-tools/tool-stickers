// BenitoSticker: apre foto, animazioni e video per l'editor e crea il file finale.
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:stickers/benito/ui/editor_model.dart';
import 'package:stickers/benito/webp_codec.dart';
import 'package:stickers/src/constants.dart';
import 'package:stickers/src/video/common.dart';
import 'package:stickers/src/video/crop_scale.dart';
import 'package:stickers/src/video/overlay_encode.dart';

const _channel = MethodChannel('it.andrelp99.benito/main');

/// Immagine ferma (un fotogramma) o animazione già pronta (GIF, WebP).
class LoadedImage {
  final List<ui.Image> frames;
  final List<int> durations;

  LoadedImage(this.frames, this.durations);

  bool get animated => frames.length > 1;

  Size get size => Size(frames.first.width.toDouble(), frames.first.height.toDouble());

  void dispose() {
    for (final f in frames) {
      f.dispose();
    }
  }
}

/// [onlyFirst]: di un'animazione prende solo il primo fotogramma.
Future<LoadedImage> loadImage(Uint8List bytes, {bool onlyFirst = false}) async {
  Future<ui.Codec> open(double side) async => ui.instantiateImageCodecWithSize(
        await ui.ImmutableBuffer.fromUint8List(bytes),
        getTargetSize: (w, h) {
          final k = min(1.0, side / max(w, h));
          return ui.TargetImageSize(width: max(1, (w * k).round()), height: max(1, (h * k).round()));
        },
      );

  var codec = await open(2048);
  final animated = codec.frameCount > 1 && !onlyFirst;
  if (animated) {
    // Tanti fotogrammi in memoria: tenerli grandi non serve, lo sticker è 512
    codec.dispose();
    codec = await open(canvasSize);
  }
  final count = animated ? codec.frameCount : 1;
  final step = (count / 100).ceil();
  final frames = <ui.Image>[];
  final durations = <int>[];
  var total = 0;
  for (var i = 0; i < count && total < maxAnimationMs; i++) {
    final f = await codec.getNextFrame();
    final ms = f.duration.inMilliseconds;
    final d = min(ms <= 0 ? 100 : ms, maxAnimationMs - total);
    total += d;
    if (i % step == 0) {
      frames.add(animated ? await _shrink(f.image) : f.image);
      durations.add(d);
    } else {
      f.image.dispose();
      durations.last += d;
    }
  }
  codec.dispose();
  return LoadedImage(frames, durations);
}

/// Il decodificatore ignora la misura richiesta per le animazioni: si riduce qui.
Future<ui.Image> _shrink(ui.Image image) async {
  final k = canvasSize / max(image.width, image.height);
  if (k >= 1) return image;
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..scale(k)
    ..drawImage(image, Offset.zero, Paint()..filterQuality = FilterQuality.medium);
  final picture = recorder.endRecording();
  final out = await picture.toImage(max(1, (image.width * k).round()), max(1, (image.height * k).round()));
  picture.dispose();
  image.dispose();
  return out;
}

/// Disegna i 512x512 finali e restituisce i pixel RGBA.
Future<Uint8List> renderRgba(ui.Image? image, EditorState state) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  if (image != null) {
    final size = ui.Size(image.width.toDouble(), image.height.toDouble());
    paintSource(canvas, image, Placement(size, state.turns, state.crop));
  }
  paintItems(canvas, state.items);
  final picture = recorder.endRecording();
  final out = await picture.toImage(stickerSize, stickerSize);
  picture.dispose();
  final data = await out.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  out.dispose();
  return data!.buffer.asUint8List();
}

Future<Uint8List?> _webp(Uint8List rgba, {required double quality, bool lossless = false}) =>
    _channel.invokeMethod<Uint8List>('encodeStatic', {
      'rgba': rgba,
      'width': stickerSize,
      'height': stickerSize,
      'quality': quality,
      'lossless': lossless,
    });

Future<Uint8List> exportStill(ui.Image image, EditorState state) async {
  final rgba = await renderRgba(image, state);
  for (final quality in [80.0, 65.0, 50.0, 35.0, 20.0]) {
    final out = await _webp(rgba, quality: quality);
    if (out != null && out.lengthInBytes <= maxStaticBytes) return out;
  }
  throw StickerTooBig();
}

class StickerTooBig implements Exception {}

Future<Uint8List> exportFrames(LoadedImage media, EditorState state, void Function(double) onProgress) async {
  const attempts = [(60.0, 80), (45.0, 60), (35.0, 40), (25.0, 30), (15.0, 20)];
  final raw = File('$mediaCacheDir/benito_edit_${DateTime.now().microsecondsSinceEpoch}.raw');
  final n = media.frames.length;
  try {
    for (final (quality, maxFrames) in attempts) {
      final step = (n / maxFrames).ceil();
      final durations = <int>[];
      final sink = await raw.open(mode: FileMode.write);
      try {
        for (var i = 0; i < n; i += step) {
          await sink.writeFrom(await renderRgba(media.frames[i], state));
          durations.add(media.durations.sublist(i, min(n, i + step)).fold(0, (a, b) => a + b));
          onProgress(min(1, (i + step) / n));
        }
      } finally {
        await sink.close();
      }
      if (durations.length < 2) break;
      final out = await _channel.invokeMethod<Uint8List>('encodeAnimated', {
        'framesPath': raw.path,
        'durations': [for (final d in durations) max(8, d)],
        'width': stickerSize,
        'height': stickerSize,
        'quality': quality,
      });
      if (out != null && out.lengthInBytes <= maxAnimatedBytes) return out;
    }
  } finally {
    if (raw.existsSync()) raw.deleteSync();
  }
  throw StickerTooBig();
}

/// Taglio della durata, poi ritaglio, scritte e codifica: il lavoro pesante è in Kotlin.
abstract final class VideoExport {
  static CropAndScaleService? _trim;
  static OverlayAndEncodeService? _encode;

  static Future<void> _firstEvent(Stream<Progress> s) =>
      s.first.timeout(const Duration(seconds: 2), onTimeout: Progress.new);

  /// I canali Android rimandano subito l'ultimo stato: va lasciato passare prima di partire,
  /// altrimenti la fine del lavoro precedente sembra la fine di quello nuovo.
  static Future<void> prepare() async {
    if (_trim != null) return;
    final trim = _trim = CropAndScaleService();
    final encode = _encode = OverlayAndEncodeService();
    await Future.wait([_firstEvent(trim.progressStream), _firstEvent(encode.progressStream)]);
  }

  static Future<void> _run(Stream<Progress> events, Future<void> Function() start, void Function(double) p) async {
    final done = Completer<void>();
    final sub = events.listen((e) {
      if (done.isCompleted) return;
      switch (e.status) {
        case Status.SUCCESS:
          done.complete();
        case Status.FAILED || Status.CANCELLED:
          done.completeError(StickerConversionException('Video: ${e.status.name}'));
        case Status.RUNNING:
          p(e.progress.clamp(0, 1));
        case Status.IDLE:
      }
    });
    try {
      await start();
      await done.future;
    } finally {
      await sub.cancel();
    }
  }

  /// Restituisce lo sticker. [onTrimmed] riceve il video tagliato finché esiste.
  static Future<Uint8List> run({
    required String video,
    required Size size,
    required Duration start,
    required Duration end,
    required EditorState state,
    required void Function(double) onProgress,
    Future<void> Function(String trimmed)? onTrimmed,
  }) async {
    await prepare();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final trimmed = File('$mediaCacheDir/benito_trim_$stamp.mp4');
    final overlay = File('$mediaCacheDir/benito_over_$stamp.webp');
    final output = File('$mediaCacheDir/benito_out_$stamp.webp');
    try {
      await _run(
        _trim!.progressStream,
        () => _trim!.start(inputFile: video, outputFile: trimmed.path, start: start, end: end),
        (v) => onProgress(v * .3),
      );
      await onTrimmed?.call(trimmed.path);
      final over = await _webp(await renderRgba(null, state), quality: 100, lossless: true);
      await overlay.writeAsBytes(over!, flush: true);

      final place = Placement(size, state.turns, state.crop);
      var quality = 60.0;
      var fps = 24;
      for (var attempt = 0; attempt < 4; attempt++) {
        await _run(
          _encode!.progressStream,
          () => _encode!.start(
            videoFile: trimmed.path,
            overlayFile: overlay.path,
            outputFile: output.path,
            config: WebPConfig(lossless: false, quality: quality, alphaCompression: 1, method: 4),
            fps: fps,
            quad: place.quad(size),
            clip: [
              place.dest.left.round(),
              place.dest.top.round(),
              place.dest.width.round(),
              place.dest.height.round(),
            ],
          ),
          (v) => onProgress(.3 + .7 * v),
        );
        final data = await output.readAsBytes();
        if (data.lengthInBytes <= maxAnimatedBytes) return data;
        // Molto oltre il limite: abbassare la qualità non basta, servono meno fotogrammi
        final kb = data.lengthInBytes / 1024;
        if (kb > 550) fps = max(5, (fps / kb * 550).round());
        quality = max(10, quality - 20);
      }
      throw StickerTooBig();
    } finally {
      for (final f in [trimmed, overlay, output]) {
        if (f.existsSync()) f.deleteSync();
      }
    }
  }
}
