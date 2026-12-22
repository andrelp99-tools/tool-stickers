// BenitoSticker: lo sticker in lavorazione, in uno spazio fisso di 512x512.
// Lo stesso codice disegna l'anteprima e il file finale, quindi coincidono.
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:stickers/src/fonts_api/fonts_registry.dart';

const double canvasSize = 512;
const Rect wholeImage = Rect.fromLTWH(0, 0, 1, 1);

/// Una cosa messa sopra l'immagine. Immutabile: le modifiche creano una copia,
/// così "Annulla" può tenere gli stati precedenti senza duplicare nulla.
sealed class StickerItem {
  const StickerItem();
}

class StrokeItem extends StickerItem {
  final Color color;
  final double width;
  final List<Offset> points;

  const StrokeItem(this.color, this.width, this.points);

  StrokeItem add(Offset p) => StrokeItem(color, width, [...points, p]);
}

class TextItem extends StickerItem {
  final int id;
  final String text;
  final String font;
  final Color color;
  final double size;
  final Color outline;
  final double outlineWidth;
  final Offset center;
  final double angle;

  const TextItem({
    required this.id,
    this.text = '',
    this.font = 'sans-serif',
    this.color = Colors.white,
    this.size = 72,
    this.outline = Colors.black,
    this.outlineWidth = 10,
    this.center = const Offset(256, 420),
    this.angle = 0,
  });

  TextItem copyWith({
    String? text,
    String? font,
    Color? color,
    double? size,
    Color? outline,
    double? outlineWidth,
    Offset? center,
    double? angle,
  }) =>
      TextItem(
        id: id,
        text: text ?? this.text,
        font: font ?? this.font,
        color: color ?? this.color,
        size: size ?? this.size,
        outline: outline ?? this.outline,
        outlineWidth: outlineWidth ?? this.outlineWidth,
        center: center ?? this.center,
        angle: angle ?? this.angle,
      );

  TextPainter _painter({bool stroke = false}) {
    double multiplier = 1;
    try {
      multiplier = FontsRegistry.sizeMultiplier(font) ?? 1;
    } catch (_) {} // caratteri non ancora caricati
    return TextPainter(
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: text,
        style: TextStyle(
          inherit: false,
          fontFamily: font,
          fontSize: size * multiplier,
          color: stroke ? null : color,
          foreground: stroke
              ? (Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = outlineWidth
                ..strokeJoin = StrokeJoin.round
                ..strokeCap = StrokeCap.round
                ..color = outline)
              : null,
        ),
      ),
    )..layout(maxWidth: canvasSize - 24);
  }

  void paint(Canvas canvas) {
    if (text.isEmpty) return;
    final fill = _painter();
    final origin = Offset(-fill.width / 2, -fill.height / 2);
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(angle);
    if (outlineWidth > 0) {
      final stroke = _painter(stroke: true)..paint(canvas, origin);
      stroke.dispose();
    }
    fill.paint(canvas, origin);
    canvas.restore();
    fill.dispose();
  }

  /// Il punto [p] cade sulla scritta (con un po' di margine per il dito)?
  bool hit(Offset p, {double slop = 24}) {
    final painter = _painter();
    final w = painter.width / 2 + slop, h = painter.height / 2 + slop;
    painter.dispose();
    final d = p - center;
    final x = d.dx * cos(-angle) - d.dy * sin(-angle);
    final y = d.dx * sin(-angle) + d.dy * cos(-angle);
    return x.abs() <= w && y.abs() <= h;
  }
}

/// Tutto quello che "Annulla" sa rimettere a posto.
class EditorState {
  final int turns;

  /// Ritaglio, da 0 a 1, sull'immagine già girata
  final Rect crop;
  final List<StickerItem> items;
  final bool cutout;

  const EditorState({this.turns = 0, this.crop = wholeImage, this.items = const [], this.cutout = false});

  EditorState copyWith({int? turns, Rect? crop, List<StickerItem>? items, bool? cutout}) => EditorState(
        turns: turns ?? this.turns,
        crop: crop ?? this.crop,
        items: items ?? this.items,
        cutout: cutout ?? this.cutout,
      );

  /// Gira di un quarto in senso orario, portandosi dietro il ritaglio.
  EditorState rotated() => copyWith(
        turns: (turns + 1) % 4,
        crop: Rect.fromLTRB(1 - crop.bottom, crop.left, 1 - crop.top, crop.right),
      );

  EditorState replaceText(TextItem t) => copyWith(items: [
        for (final i in items)
          if (i is TextItem && i.id == t.id) t else i
      ]);

  bool get untouched => turns == 0 && crop == wholeImage && !cutout && !items.any(isVisible);

  static bool isVisible(StickerItem i) => i is! TextItem || i.text.trim().isNotEmpty;
}

/// Dove finisce l'immagine di partenza dentro i 512x512.
class Placement {
  final Rect dest;
  final Matrix4 matrix;

  Placement._(this.dest, this.matrix);

  /// Il lato lungo del ritaglio diventa 512, l'altro resta in proporzione, al centro.
  factory Placement(Size source, int turns, Rect crop) {
    final rotated = turns.isOdd ? source.flipped : source;
    final cut = Rect.fromLTRB(crop.left * rotated.width, crop.top * rotated.height, crop.right * rotated.width,
        crop.bottom * rotated.height);
    final k = canvasSize / max(cut.width, cut.height);
    final dest = Rect.fromCenter(
        center: const Offset(canvasSize / 2, canvasSize / 2), width: cut.width * k, height: cut.height * k);
    final m = Matrix4.identity()
      ..translateByDouble(dest.left, dest.top, 0, 1)
      ..scaleByDouble(k, k, 1, 1)
      ..translateByDouble(-cut.left, -cut.top, 0, 1);
    switch (turns % 4) {
      case 1:
        m
          ..translateByDouble(source.height, 0, 0, 1)
          ..rotateZ(pi / 2);
      case 2:
        m
          ..translateByDouble(source.width, source.height, 0, 1)
          ..rotateZ(pi);
      case 3:
        m
          ..translateByDouble(0, source.width, 0, 1)
          ..rotateZ(-pi / 2);
    }
    return Placement._(dest, m);
  }

  /// Angoli dell'immagine intera (alto sx, alto dx, basso sx, basso dx) in coordinate
  /// OpenGL da -1 a 1: servono al codificatore video.
  List<double> quad(Size source) => [
        for (final p in [
          Offset.zero,
          Offset(source.width, 0),
          Offset(0, source.height),
          Offset(source.width, source.height),
        ])
          ...() {
            final q = MatrixUtils.transformPoint(matrix, p);
            return [q.dx / canvasSize * 2 - 1, q.dy / canvasSize * 2 - 1];
          }()
      ];
}

void paintSource(Canvas canvas, ui.Image image, Placement place) {
  canvas
    ..save()
    ..clipRect(place.dest)
    ..transform(place.matrix.storage)
    ..drawImage(image, Offset.zero, Paint()..filterQuality = FilterQuality.medium)
    ..restore();
}

void paintItems(Canvas canvas, List<StickerItem> items) {
  for (final item in items) {
    switch (item) {
      case TextItem():
        item.paint(canvas);
      case StrokeItem(:final color, :final width, :final points):
        final paint = Paint()
          ..color = color
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke;
        if (points.length == 1) {
          canvas.drawCircle(points.first, width / 2, Paint()..color = color);
        } else {
          final path = Path()..moveTo(points.first.dx, points.first.dy);
          for (var i = 1; i < points.length - 1; i++) {
            final mid = (points[i] + points[i + 1]) / 2;
            path.quadraticBezierTo(points[i].dx, points[i].dy, mid.dx, mid.dy);
          }
          path.lineTo(points.last.dx, points.last.dy);
          canvas.drawPath(path, paint);
        }
    }
  }
}

/// Proporzioni del ritaglio: null = libero.
const cropRatios = <(String, double)>[
  ('1:1', 1),
  ('3:2', 3 / 2),
  ('16:9', 16 / 9),
  ('2:3', 2 / 3),
  ('9:16', 9 / 16),
];

/// Il ritaglio più grande con proporzioni [ratio], al centro dell'immagine girata.
Rect centeredCrop(Size rotated, double ratio) {
  final own = rotated.width / rotated.height;
  final w = own > ratio ? ratio / own : 1.0;
  final h = own > ratio ? 1.0 : own / ratio;
  return Rect.fromLTWH((1 - w) / 2, (1 - h) / 2, w, h);
}

/// Sposta un angolo ([corner]: 0 alto sx, 1 alto dx, 2 basso sx, 3 basso dx) in [to].
/// [ratio] è larghezza/altezza in unità dell'immagine da 0 a 1, null se libero.
Rect dragCorner(Rect crop, int corner, Offset to, {double? ratio, double minSide = .08}) {
  final left = corner.isEven, top = corner < 2;
  final fixed = Offset(left ? crop.right : crop.left, top ? crop.bottom : crop.top);
  final maxW = left ? fixed.dx : 1 - fixed.dx;
  final maxH = top ? fixed.dy : 1 - fixed.dy;
  var w = (left ? fixed.dx - to.dx : to.dx - fixed.dx).clamp(min(minSide, maxW), maxW);
  var h = (top ? fixed.dy - to.dy : to.dy - fixed.dy).clamp(min(minSide, maxH), maxH);
  if (ratio != null) {
    w = min(max(w, h * ratio), min(maxW, maxH * ratio));
    h = w / ratio;
  }
  return Rect.fromLTRB(
    left ? fixed.dx - w : fixed.dx,
    top ? fixed.dy - h : fixed.dy,
    left ? fixed.dx : fixed.dx + w,
    top ? fixed.dy : fixed.dy + h,
  );
}

Rect moveCrop(Rect crop, Offset delta) => crop.shift(Offset(
      delta.dx.clamp(-crop.left, 1 - crop.right),
      delta.dy.clamp(-crop.top, 1 - crop.bottom),
    ));
