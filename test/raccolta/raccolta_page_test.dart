import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stickers/benito/raccolta/raccolta.dart';
import 'package:stickers/benito/raccolta/raccolta_page.dart';
import 'package:stickers/benito/ui/theme.dart';
import 'package:stickers/src/constants.dart';
import 'package:stickers/src/globals.dart';
import 'package:stickers/src/settings/settings_controller.dart';
import 'package:stickers/src/settings/settings_service.dart';

import 'finto_whatsapp.dart';

void main() {
  testWidgets('cartella, scelta, pacchetto nuovo, annulla, doppioni', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    late Raccolta r;
    late Directory tmp;
    await t.runAsync(() async {
      tmp = await Directory.systemTemp.createTemp('raccolta_page');
      packsDir = '${tmp.path}/packs';
      mediaCacheDir = '${tmp.path}/media';
      await Directory(packsDir).create();
      SharedPreferences.setMockInitialValues({'locale': 'it'});
      final service = SettingsService();
      await service.waitForInit();
      settingsController = SettingsController(service);
      await settingsController.loadSettings();
      packs = [];
      final wa = FakeWhatsApp()..ready = false;
      wa.add('birra_si');
      wa.add('palla');
      wa.add('palla_ricompressa');
      r = Raccolta.forTest('${tmp.path}/raccolta');
    });
    // Il lavoro sui file è vero: serve tempo reale fra un fotogramma e l'altro.
    Future<void> waitFor(Finder f) async {
      for (var i = 0; i < 200 && f.evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await t.pump(const Duration(milliseconds: 40));
      }
      await t.pump(const Duration(milliseconds: 400));
      expect(f, findsOneWidget);
    }

    await t.pumpWidget(MaterialApp(theme: benitoTheme(Brightness.light), home: RaccoltaPage(raccolta: r)));
    await waitFor(find.text('Scegli la cartella'));
    await t.tap(find.text('Scegli la cartella'));
    await waitFor(find.text('Doppioni 1'));
    expect(find.text('Da ordinare 3'), findsOneWidget);

    await t.tap(find.bySemanticsLabel('Sticker 3'));
    await waitFor(find.text('1 scelti'));
    await t.tap(find.text('Metti in un pacchetto'));
    await waitFor(find.text('Crea'));
    await t.enterText(find.byType(TextField), 'Bar');
    await t.tap(find.text('Crea'));
    await waitFor(find.text('Da ordinare 2'));
    expect(packs.single.title, 'Bar');

    await waitFor(find.text('Annulla'));
    await t.tap(find.text('Annulla'));
    await waitFor(find.text('Da ordinare 3'));
    expect(packs, isEmpty);

    await t.ensureVisible(find.text('Doppioni 1'));
    await t.tap(find.text('Doppioni 1'));
    await waitFor(find.text('Scarta il doppione'));
    await t.tap(find.text('Scarta il doppione'));
    await waitFor(find.text('Doppioni 0'));
    expect(find.text('Da ordinare 2'), findsOneWidget);
    addTearDown(() => tmp.deleteSync(recursive: true));
  });
}
