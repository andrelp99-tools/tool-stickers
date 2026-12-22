// BenitoSticker: riconosce gli sticker uguali anche se ricompressi. WhatsApp tiene già
// un solo file per contenuto identico, quindi confrontare i byte non basterebbe.
import 'dart:typed_data';
import 'dart:ui' as ui;

const int _grid = 16;
const int _decode = 128;

/// Lunghezza di una firma: griglia 16x16, RGBA premoltiplicato.
const int signatureLength = _grid * _grid * 4;

/// Differenze massime (su 255) fra due firme dello stesso sticker: media e nel punto peggiore.
/// Il secondo limite separa gli sticker che cambiano solo per una scritta o un dettaglio.
const double _maxMean = 2.5;
const int _maxCell = 12;

/// Firma del primo fotogramma. Null se l'immagine non si decodifica.
Future<Uint8List?> stickerSignature(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: _decode, targetHeight: _decode);
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    frame.image.dispose();
    codec.dispose();
    return data == null ? null : _average(data.buffer.asUint8List());
  } catch (_) {
    return null;
  }
}

Uint8List _average(Uint8List rgba) {
  const cell = _decode ~/ _grid;
  final out = Uint8List(signatureLength);
  for (var gy = 0; gy < _grid; gy++) {
    for (var gx = 0; gx < _grid; gx++) {
      for (var c = 0; c < 4; c++) {
        var sum = 0;
        for (var y = 0; y < cell; y++) {
          for (var x = 0; x < cell; x++) {
            sum += rgba[((gy * cell + y) * _decode + gx * cell + x) * 4 + c];
          }
        }
        out[(gy * _grid + gx) * 4 + c] = sum ~/ (cell * cell);
      }
    }
  }
  return out;
}

bool sameSticker(Uint8List a, Uint8List b) {
  var sum = 0;
  const limit = _maxMean * signatureLength;
  for (var i = 0; i < signatureLength; i++) {
    final d = (a[i] - b[i]).abs();
    if (d > _maxCell) return false;
    sum += d;
    if (sum > limit) return false;
  }
  return true;
}

/// Una firma da confrontare. Gli animati si confrontano solo con gli animati.
typedef Candidate = ({String id, bool animated, Uint8List signature});

/// Raggruppa gli sticker uguali: per ogni id, l'id del primo uguale in ordine di elenco (se stesso se unico).
/// Funzione pura, da usare con compute().
Map<String, String> groupSame(List<Candidate> items) {
  // I primi di ogni gruppo, divisi per luminosità media: si confrontano solo quelli vicini.
  final buckets = <(bool, int), List<Candidate>>{};
  final result = <String, String>{};
  for (final item in items) {
    final mean = item.signature.fold<int>(0, (s, v) => s + v) / signatureLength;
    final bucket = mean ~/ _maxMean;
    Candidate? match;
    for (var b = bucket - 1; b <= bucket + 1 && match == null; b++) {
      for (final first in buckets[(item.animated, b)] ?? const <Candidate>[]) {
        if (sameSticker(first.signature, item.signature)) {
          match = first;
          break;
        }
      }
    }
    result[item.id] = match?.id ?? item.id;
    if (match == null) buckets.putIfAbsent((item.animated, bucket), () => []).add(item);
  }
  return result;
}
