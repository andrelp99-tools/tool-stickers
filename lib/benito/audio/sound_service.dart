// BenitoSticker: collegamento con la parte Android dell'audio (BenitoAudioPlugin).
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:stickers/benito/audio/sound_files.dart';
import 'package:stickers/src/constants.dart';
import 'package:stickers/src/data/load_store.dart';
import 'package:stickers/src/data/sticker.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/globals.dart';

class SoundService {
  static const _channel = MethodChannel('it.andrelp99.benito/audio');

  /// Chiamato quando l'ascolto arriva alla fine.
  static void onPlayEnded(void Function()? callback) => _channel.setMethodCallHandler(
      callback == null ? null : (call) async => call.method == 'playEnded' ? callback() : null);

  /// Android 10 o successivo.
  static Future<bool> supported() async => await _channel.invokeMethod<bool>('supported') ?? false;

  static Future<int> duration(String path) async => await _channel.invokeMethod<int>('duration', {'path': path}) ?? 0;

  static Future<List<double>> peaks(String path, int count) async =>
      await _channel.invokeListMethod<double>('peaks', {'path': path, 'count': count}) ?? const <double>[];

  /// Crea [output] (.opus) con il pezzo [startMs, endMs) di [input], che può essere anche un video.
  static Future<int> convert(String input, String output, int startMs, int endMs) async =>
      (await _channel.invokeMethod<int>(
          'convert', {'input': input, 'output': output, 'startMs': startMs, 'endMs': endMs}))!;

  static Future<void> play(String path) => _channel.invokeMethod('play', {'path': path});

  static Future<void> stopPlay() => _channel.invokeMethod('stopPlay');

  static Future<bool> micPermission() async => await _channel.invokeMethod<bool>('micPermission') ?? false;

  static Future<void> startRecord(String path) => _channel.invokeMethod('startRecord', {'path': path});

  static Future<bool> stopRecord() async => await _channel.invokeMethod<bool>('stopRecord') ?? false;

  /// Apre YTDLnis, con il link se c'è. false se non è installata.
  static Future<bool> openDownloader([String? link]) async =>
      await _channel.invokeMethod<bool>('openDownloader', {'link': link}) ?? false;

  static Future<bool> whatsAppPlaysSounds() async {
    final v = await _channel.invokeMethod<String>('waVersion');
    return v == null || whatsAppSupportsSounds(v);
  }

  /// File di lavoro. Non in [mediaCacheDir]: quella si svuota a ogni sticker salvato.
  static Future<String> tempFile(String extension) async {
    final dir = Directory('$mediaCacheDir/../benito_sound');
    await dir.create(recursive: true);
    return '${dir.path}/${DateTime.now().microsecondsSinceEpoch}.$extension';
  }

  static Future<void> clearTemp() async {
    final dir = Directory('$mediaCacheDir/../benito_sound');
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}

/// Mette [source] (.opus già pronto) su [sticker]; null toglie l'audio.
Future<void> setStickerSound(StickerPack pack, Sticker sticker, String? source) async {
  final old = sticker.sound;
  sticker.sound = await copySound(source, '$packsDir/${pack.id}/sound_${DateTime.now().microsecondsSinceEpoch}.opus');
  deleteSound(old);
  pack.onEdit();
  savePacks(packs);
}
