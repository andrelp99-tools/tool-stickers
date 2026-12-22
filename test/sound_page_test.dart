import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stickers/benito/audio/sound_page.dart';
import 'package:stickers/benito/ui/theme.dart';
import 'package:stickers/src/constants.dart';
import 'package:stickers/src/data/sticker.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/globals.dart';
import 'package:stickers/src/settings/settings_controller.dart';
import 'package:stickers/src/settings/settings_service.dart';

void main() {
  testWidgets('taglia, ascolta e registra', (tester) async {
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({'locale': 'it'});
      final service = SettingsService();
      await service.waitForInit();
      settingsController = SettingsController(service);
      await settingsController.loadSettings();
    });
    mediaCacheDir = '/tmp/benito_test/media';
    packs = [];
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('it.andrelp99.benito/audio'),
        (call) async {
      calls.add(call);
      return switch (call.method) {
        'duration' => 42000,
        'peaks' => List.filled(120, .5),
        'convert' => 5000,
        'micPermission' || 'stopRecord' => true,
        _ => null,
      };
    });
    MethodCall last(String method) => calls.lastWhere((c) => c.method == method);

    final sticker = Sticker('assets/transparent.webp', ['😀']);
    final pack = StickerPack('t', 'a', 'id', [sticker], '0', true);
    await tester.pumpWidget(MaterialApp(
        theme: benitoTheme(Brightness.light),
        home: SoundPage(pack, sticker, input: 'v.mp4', startMs: 12300, endMs: 17300)));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();
    expect(find.text('Inizio 0:12,4'), findsOneWidget);
    await tester.tap(find.text('Ascolta'));
    await tester.pumpAndSettle();
    expect(last('convert').arguments, containsPair('startMs', 12400));
    expect(last('convert').arguments, containsPair('endMs', 17400));
    expect(find.text('Ferma'), findsOneWidget);

    // In fondo al file il pezzo resta dentro la durata
    await tester.drag(find.byType(Waveform), const Offset(600, 0));
    await tester.pump();
    expect(find.text('Inizio 0:37,0'), findsOneWidget);

    // La registrazione si ferma da sola a 10 secondi e diventa il nuovo audio
    await tester.tap(find.text('Microfono'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Registro… 4 s'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pumpAndSettle();
    expect(last('duration').arguments['path'], last('startRecord').arguments['path']);
  });
}
