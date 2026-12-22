// BenitoSticker: file audio degli sticker (.opus), regole di WhatsApp e link condivisi.
// Niente Flutter qui dentro: si prova con i soli test Dart.
import 'dart:io';
import 'dart:typed_data';

const int maxSoundBytes = 256 * 1024;
const int maxSoundMs = 10000;

/// Prima versione di WhatsApp per Android che suona gli sticker delle altre app.
const List<int> minWhatsAppForSounds = [2, 26, 48, 10];

/// Copia l'audio [source] in [target]. Restituisce [target], o null se non c'è niente da copiare.
Future<String?> copySound(String? source, String target) async {
  if (source == null || !File(source).existsSync()) return null;
  await File(source).copy(target);
  return target;
}

void deleteSound(String? path) {
  if (path == null) return;
  final f = File(path);
  if (f.existsSync()) f.deleteSync();
}

bool _ascii(Uint8List b, int at, String text) {
  if (b.length < at + text.length) return false;
  for (var i = 0; i < text.length; i++) {
    if (b[at + i] != text.codeUnitAt(i)) return false;
  }
  return true;
}

/// Durata di un file Ogg Opus, misurata come fa WhatsApp. -1 se non è leggibile.
int opusDurationMs(Uint8List b) {
  if (b.length < 47 || !_ascii(b, 0, 'OggS') || !_ascii(b, 28, 'OpusHead')) return -1;
  final preSkip = b[38] | (b[39] << 8);
  for (var i = b.length - 27; i >= 0; i--) {
    if (_ascii(b, i, 'OggS')) {
      final granule = ByteData.sublistView(b).getInt64(i + 6, Endian.little);
      return granule <= preSkip ? -1 : (granule - preSkip) * 1000 ~/ 48000;
    }
  }
  return -1;
}

/// Gli stessi controlli che WhatsApp fa quando si aggiunge il pacchetto.
bool isValidSound(Uint8List b) {
  if (b.length > maxSoundBytes) return false;
  final ms = opusDurationMs(b);
  return ms > 0 && ms <= maxSoundMs;
}

bool whatsAppSupportsSounds(String version) {
  final v = RegExp(r'\d+').allMatches(version).map((m) => int.parse(m[0]!)).toList();
  for (var i = 0; i < minWhatsAppForSounds.length; i++) {
    final n = i < v.length ? v[i] : 0;
    if (n != minWhatsAppForSounds[i]) return n > minWhatsAppForSounds[i];
  }
  return true;
}

/// Il link YouTube dentro un testo condiviso, se c'è.
String? youTubeLink(String? text) {
  for (final m in RegExp(r'https?://\S+').allMatches(text ?? '')) {
    final host = Uri.tryParse(m[0]!)?.host.toLowerCase() ?? '';
    if (host == 'youtu.be' || host == 'youtube.com' || host.endsWith('.youtube.com')) return m[0];
  }
  return null;
}
