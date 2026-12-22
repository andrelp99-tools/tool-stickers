// BenitoSticker: legge dall'intestazione WebP misure, animazione ed emoji,
// senza decodificare l'immagine (con migliaia di sticker sarebbe lento).
import 'dart:convert';
import 'dart:typed_data';

import 'package:stickers/benito/webp_codec.dart';

class StickerInfo {
  final int width;
  final int height;
  final bool animated;

  /// Emoji scritte da WhatsApp nel file (blocco EXIF), al massimo 3.
  final List<String> emojis;

  const StickerInfo(this.width, this.height, this.animated, this.emojis);

  /// Va bene per WhatsApp così com'è, senza ricodificarlo.
  bool readyForWhatsApp(int bytes) =>
      width == stickerSize && height == stickerSize && bytes <= (animated ? maxAnimatedBytes : maxStaticBytes);
}

/// Null se [b] non è un WebP leggibile.
StickerInfo? readStickerInfo(Uint8List b) {
  if (b.length < 20 || _tag(b, 0) != 'RIFF' || _tag(b, 8) != 'WEBP') return null;
  final data = ByteData.sublistView(b);
  int? width, height;
  var frames = 0;
  var emojis = const <String>[];
  var pos = 12;
  while (pos + 8 <= b.length) {
    final tag = _tag(b, pos);
    final size = data.getUint32(pos + 4, Endian.little);
    final start = pos + 8;
    final end = start + size;
    if (end > b.length) break;
    if (tag == 'VP8X' && size >= 10) {
      width = 1 + _u24(b, start + 4);
      height = 1 + _u24(b, start + 7);
    } else if (tag == 'VP8 ' && size >= 10) {
      width ??= data.getUint16(start + 6, Endian.little) & 0x3fff;
      height ??= data.getUint16(start + 8, Endian.little) & 0x3fff;
    } else if (tag == 'VP8L' && size >= 5) {
      final bits = data.getUint32(start + 1, Endian.little);
      width ??= 1 + (bits & 0x3fff);
      height ??= 1 + ((bits >> 14) & 0x3fff);
    } else if (tag == 'ANMF') {
      frames++;
    } else if (tag == 'EXIF') {
      emojis = _emojis(Uint8List.sublistView(b, start, end));
    }
    pos = end + (size & 1);
  }
  if (width == null || height == null) return null;
  return StickerInfo(width, height, frames > 1, emojis);
}

/// WhatsApp mette nel blocco EXIF un piccolo JSON: {"sticker-pack-name":…,"emojis":["😂"]}.
List<String> _emojis(Uint8List exif) {
  final from = exif.indexOf(0x7b), to = exif.lastIndexOf(0x7d);
  if (from < 0 || to < from) return const [];
  try {
    final json = jsonDecode(utf8.decode(Uint8List.sublistView(exif, from, to + 1)));
    final list = json is Map ? json['emojis'] : null;
    if (list is! List) return const [];
    return list.whereType<String>().where((e) => e.trim().isNotEmpty).take(3).toList();
  } on FormatException {
    return const [];
  }
}

String _tag(Uint8List b, int at) => String.fromCharCodes(b, at, at + 4);

int _u24(Uint8List b, int at) => b[at] | b[at + 1] << 8 | b[at + 2] << 16;
