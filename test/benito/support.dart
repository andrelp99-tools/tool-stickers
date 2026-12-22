// Prepara un'app finta: cartelle temporanee, sticker disegnati al volo, canali Android simulati.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stickers/benito/sticker_clipboard.dart';
import 'package:stickers/benito/ui/home_page.dart';
import 'package:stickers/benito/ui/pack_page.dart';
import 'package:stickers/benito/ui/theme.dart';
import 'package:stickers/generated/intl/app_localizations.dart';
import 'package:stickers/src/constants.dart';
import 'package:stickers/src/data/sticker.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/globals.dart';
import 'package:stickers/src/settings/settings_controller.dart';
import 'package:stickers/src/settings/settings_service.dart';

late Directory root;

/// Pixel dell'ultimo sticker mandato al codificatore.
Uint8List? lastRgba;
final Set<String> inWhatsApp = {};

const _tints = [
  [255, 96, 68], [255, 200, 51], [61, 92, 245], [255, 158, 211], [95, 211, 141], [141, 210, 255], //
];

Uint8List drawSticker(int seed, {int w = 256, int h = 256}) {
  final im = img.Image(width: w, height: h, numChannels: 4);
  final t = _tints[seed % _tints.length];
  final fill = img.ColorRgba8(t[0], t[1], t[2], 255);
  final white = img.ColorRgba8(255, 255, 255, 255), ink = img.ColorRgba8(23, 23, 27, 255);
  final r = min(w, h) ~/ 2 - 8, cx = w ~/ 2, cy = h ~/ 2;
  img.fillCircle(im, x: cx, y: cy, radius: r, color: white);
  img.fillCircle(im, x: cx, y: cy, radius: r - 12, color: fill);
  final e = r ~/ 3;
  img.fillCircle(im, x: cx - e, y: cy - e ~/ 2, radius: r ~/ 9, color: ink);
  img.fillCircle(im, x: cx + e, y: cy - e ~/ 2, radius: r ~/ 9, color: ink);
  img.fillRect(im, x1: cx - e, y1: cy + e, x2: cx + e, y2: cy + e + 10 + (seed % 3) * 8, color: ink);
  return img.encodePng(im);
}

StickerPack addPack(String title, int count, {bool animated = false}) {
  final id = 'pack_${title.toLowerCase().replaceAll(' ', '_')}';
  final dir = Directory('$packsDir/$id')..createSync(recursive: true);
  final pack = StickerPack(
    title,
    'Benito',
    id,
    [
      for (var i = 0; i < count; i++)
        Sticker((File('${dir.path}/s$i.webp')..writeAsBytesSync(drawSticker(i + title.length))).path, ['❤'])
    ],
    '1',
    animated,
  );
  packs.add(pack);
  return pack;
}

Future<void> setUpApp() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  root = Directory.systemTemp.createTempSync('benito_test_');
  packsDir = '${root.path}/packs';
  cacheDir = '${root.path}/cache';
  mediaCacheDir = '${root.path}/cache/media';
  exportCacheDir = '${root.path}/cache/exported';
  fontsCacheDir = '${root.path}/cache/fonts';
  for (final d in [packsDir, mediaCacheDir, exportCacheDir, fontsCacheDir]) {
    Directory(d).createSync(recursive: true);
  }
  packs = [];
  inWhatsApp.clear();
  lastRgba = null;
  SharedPreferences.setMockInitialValues({'locale': 'it'});
  final service = SettingsService();
  await service.waitForInit();
  settingsController = SettingsController(service);
  await settingsController.loadSettings();
  await StickerClipboard.instance.clear();

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('it.andrelp99.benito/main'),
    (call) async {
      final args = call.arguments as Map?;
      switch (call.method) {
        case 'waIsAdded':
          return inWhatsApp.contains(args!['identifier']);
        case 'encodeStatic':
          lastRgba = args!['rgba'] as Uint8List;
          return img.encodePng(img.Image.fromBytes(
              width: 512, height: 512, bytes: Uint8List.fromList(lastRgba!).buffer, numChannels: 4));
        case 'keyboardEnabled':
          return false;
      }
      return null;
    },
  );
}

void tearDownApp() {
  if (root.existsSync()) root.deleteSync(recursive: true);
}

Widget testApp({ThemeMode mode = ThemeMode.light, Widget? home}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      locale: const Locale('it'),
      supportedLocales: const [Locale('it'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: benitoTheme(Brightness.light),
      darkTheme: benitoTheme(Brightness.dark),
      themeMode: mode,
      onGenerateRoute: (s) => MaterialPageRoute(
        settings: s,
        builder: (_) =>
            s.name == '/pack' ? BenitoPackPage(s.arguments as StickerPack) : (home ?? const BenitoHomePage()),
      ),
    );

/// Fa avanzare insieme file veri e animazioni.
Future<void> settle(WidgetTester tester, [int rounds = 12]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> tapAnd(WidgetTester tester, Finder f, [int rounds = 12]) async {
  await tester.tap(f);
  await settle(tester, rounds);
}

/// Aspetta che succeda qualcosa che dipende da tanti file letti e scritti uno dopo l'altro.
Future<void> until(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 60 && !ready(); i++) {
    await settle(tester, 2);
  }
  await settle(tester, 14);
}

void phone(WidgetTester tester, [Size size = const Size(400, 860), double ratio = 2]) {
  tester.view.devicePixelRatio = ratio;
  tester.view.physicalSize = size * ratio;
  addTearDown(tester.view.reset);
}
