import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stickers/benito/ui/editor_page.dart';
import 'package:stickers/benito/ui/undo.dart';
import 'package:stickers/benito/ui/widgets.dart';
import 'package:stickers/benito/sticker_clipboard.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/globals.dart';

import 'support.dart';

void main() {
  setUp(setUpApp);
  tearDown(tearDownApp);

  Future<void> openPack(WidgetTester tester, StickerPack p) async {
    phone(tester);
    await tester.pumpWidget(testApp());
    await settle(tester);
    await tapAnd(tester, find.text(p.title));
  }

  test('Annulla rimette sticker, file e pacchetti com\'erano', () async {
    final a = addPack('Gatti', 5), b = addPack('Meme', 28);
    final before = List.of(a.stickers);
    final undo = await UndoPoint.capture([a]);
    await mergePack(a, b, move: true);
    expect(packs.map((p) => p.title), ['Meme', 'Meme 2']);
    expect(File(before.first.source).existsSync(), isFalse);
    await undo.restore();
    expect(packs, [a, b]);
    expect(a.stickers, before);
    expect(b.stickers.length, 28);
    expect(before.every((s) => File(s.source).existsSync()), isTrue);
  });

  testWidgets('casa vuota e casa con ricerca', (tester) async {
    phone(tester);
    await tester.pumpWidget(testApp());
    await settle(tester, 3);
    expect(find.text('Qui vedrai i tuoi pacchetti.'), findsOneWidget);

    addPack('Gatti', 4);
    addPack('Meme', 3, animated: true);
    homeState!.update();
    await settle(tester);
    await tapAnd(tester, find.byTooltip('Cerca e filtra'));
    await tapAnd(tester, find.text('Animati'));
    expect(find.text('Gatti'), findsNothing);
    expect(find.text('Meme'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'zzz');
    await settle(tester, 3);
    expect(find.text('Nessun pacchetto con questo nome.'), findsOneWidget);
  });

  testWidgets('scegliere due sticker, eliminarli e annullare', (tester) async {
    final p = addPack('Gatti', 5);
    await openPack(tester, p);
    await tester.longPress(find.byType(StickerCell).at(0));
    await settle(tester, 4);
    await tapAnd(tester, find.byType(StickerCell).at(1));
    expect(find.text('2 scelti'), findsOneWidget);
    await tapAnd(tester, find.text('Elimina'), 1);
    await until(tester, () => find.text('Annulla').evaluate().isNotEmpty);
    expect(p.stickers.length, 3);
    expect(find.text('2 sticker eliminati'), findsOneWidget);
    await tapAnd(tester, find.text('Annulla'), 1);
    await until(tester, () => find.text('Annullato').evaluate().isNotEmpty);
    expect(p.stickers.length, 5);
    expect(find.byType(StickerCell), findsNWidgets(5));
  });

  testWidgets('eliminare il pacchetto torna a casa, Annulla lo riporta', (tester) async {
    final p = addPack('Gatti', 5);
    await openPack(tester, p);
    await tester.ensureVisible(find.text('Elimina'));
    await tapAnd(tester, find.text('Elimina'), 1);
    await until(tester, () => find.text('Annulla').evaluate().isNotEmpty);
    expect(packs, isEmpty);
    await tapAnd(tester, find.text('Annulla'), 1);
    await until(tester, () => find.text('Annullato').evaluate().isNotEmpty);
    expect(packs.single.stickers.length, 5);
    expect(find.text('Gatti'), findsOneWidget);
  });

  testWidgets('spostare in un altro pacchetto mostra solo quelli dello stesso tipo', (tester) async {
    final a = addPack('Gatti', 5), b = addPack('Meme', 3);
    addPack('Mossi', 3, animated: true);
    await openPack(tester, a);
    await tester.longPress(find.byType(StickerCell).first);
    await settle(tester, 4);
    await tapAnd(tester, find.text('Sposta in…'));
    expect(find.text('Meme'), findsOneWidget);
    expect(find.text('Mossi'), findsNothing);
    await tapAnd(tester, find.text('Meme'), 1);
    await until(tester, () => find.text('Annulla').evaluate().isNotEmpty);
    expect((a.stickers.length, b.stickers.length), (4, 4));
  });

  testWidgets('copia e incolla', (tester) async {
    final a = addPack('Gatti', 2);
    await openPack(tester, a);
    await tapAnd(tester, find.text('Copia tutti'));
    expect(StickerClipboard.instance.length, 2);
    await tapAnd(tester, find.text('Incolla (2)'), 25);
    expect(a.stickers.length, 4);
  });

  group('editor', () {
    Future<StickerPack> openPhoto(WidgetTester tester, {Size size = const Size(400, 860)}) async {
      final p = addPack('Gatti', 3);
      final photo = File('${root.path}/foto.png')..writeAsBytesSync(drawSticker(2, w: 400, h: 200));
      phone(tester, size);
      await tester.pumpWidget(testApp());
      await settle(tester, 4);
      openNewStickerEditor(navigatorKey.currentContext!, photo.path, video: false);
      await settle(tester);
      return p;
    }

    int alpha(int x, int y) => lastRgba![(y * 512 + x) * 4 + 3];

    testWidgets('foto nuova: ruota, scrivi, salva', (tester) async {
      final p = await openPhoto(tester);
      await tapAnd(tester, find.text('Ruota'));
      await tapAnd(tester, find.text('Testo'));
      await tester.enterText(find.byType(TextField), 'Ciao');
      await settle(tester, 4);
      await tapAnd(tester, find.text('Salva'), 30);
      expect(p.stickers.length, 4);
      expect(find.byType(EditorPage), findsNothing);
      expect(find.text('Sticker salvato in Gatti'), findsOneWidget);
      // Girata: 400x200 diventa una colonna larga 256 al centro, i lati restano trasparenti
      expect(alpha(20, 256), 0);
      expect(alpha(256, 256), 255);
    });

    testWidgets('disegno, annulla e ripeti', (tester) async {
      await openPhoto(tester);
      await tapAnd(tester, find.text('Disegna'));
      final stage = find.byType(FittedBox).first;
      await tester.dragFrom(tester.getTopLeft(stage) + const Offset(30, 30), const Offset(200, 0));
      await settle(tester, 4);
      final undo = find.byTooltip('Annulla modifica'), redo = find.byTooltip('Ripeti modifica');
      await tapAnd(tester, undo, 3);
      expect(
          tester.widget<IconButton>(find.ancestor(of: undo, matching: find.byType(IconButton)).first).onPressed, isNull);
      await tapAnd(tester, redo, 3);
      await tapAnd(tester, find.text('Salva'), 30);
      final k = 512 / tester.getSize(find.byType(MaterialApp)).width;
      expect(k, greaterThan(0));
      final row = [for (var y = 0; y < 100; y++) alpha(200, y)];
      expect(row.any((a) => a == 255), isTrue, reason: 'il tratto deve esserci nel file');
    });

    testWidgets('sticker già salvato: cambiare solo le emoji non tocca il file', (tester) async {
      final p = addPack('Gatti', 3);
      final file = p.stickers.first.source;
      await openPack(tester, p);
      await tapAnd(tester, find.byType(StickerCell).first);
      expect(find.byType(EditorPage), findsOneWidget);
      await tapAnd(tester, find.text('Emoji'));
      await tester.ensureVisible(find.text('😂'));
      await tapAnd(tester, find.text('😂'), 3);
      await tapAnd(tester, find.text('Salva'), 30);
      expect(p.stickers.first.emojis, ['❤', '😂']);
      expect(p.stickers.first.source, file);
      expect(lastRgba, isNull);
    });

    testWidgets('sticker già salvato: la modifica si può annullare', (tester) async {
      final p = addPack('Gatti', 3);
      final file = p.stickers.first.source;
      await openPack(tester, p);
      await tapAnd(tester, find.byType(StickerCell).first);
      await tapAnd(tester, find.text('Ruota'), 3);
      await tapAnd(tester, find.text('Salva'), 30);
      expect(p.stickers.length, 3);
      expect(p.stickers.first.source, isNot(file));
      await until(tester, () => find.text('Annulla').evaluate().isNotEmpty);
      await tapAnd(tester, find.text('Annulla'), 1);
      await until(tester, () => find.text('Annullato').evaluate().isNotEmpty);
      expect(p.stickers.first.source, file);
      expect(File(file).existsSync(), isTrue);
    });

    testWidgets('sticker con audio: la copia in un altro pacchetto porta con sé il suono', (tester) async {
      final a = addPack('Gatti', 3), b = addPack('Meme', 2);
      final s = a.stickers.first..sound = '${root.path}/packs/${a.id}/voce.opus';
      File(s.sound!).writeAsBytesSync([1, 2, 3]);
      await openPack(tester, a);
      await tapAnd(tester, find.byType(StickerCell).first);
      expect(find.text('Suono'), findsOneWidget);
      await tapAnd(tester, find.bySemanticsLabel('Salva in Gatti'));
      await tapAnd(tester, find.text('Meme').last);
      await tapAnd(tester, find.text('Salva'), 1);
      await until(tester, () => b.stickers.length == 3);
      expect(b.stickers.last.sound, isNotNull);
      expect(b.stickers.last.sound, isNot(s.sound));
      expect(File(b.stickers.last.sound!).readAsBytesSync(), [1, 2, 3]);
      expect(a.stickers.length, 3);
    });

    testWidgets('uscire con modifiche chiede conferma', (tester) async {
      await openPhoto(tester);
      await tapAnd(tester, find.text('Ruota'), 3);
      await tapAnd(tester, find.byTooltip('Indietro'));
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    for (final size in [const Size(320, 568), const Size(360, 740), const Size(860, 400), const Size(768, 1024)]) {
      testWidgets('nessun elemento fuori schermo a ${size.width.round()}x${size.height.round()}', (tester) async {
        await openPhoto(tester, size: size);
        for (final t in ['Ritaglia', 'Testo', 'Disegna', 'Emoji']) {
          await tester.ensureVisible(find.text(t));
          await settle(tester, 2);
          await tapAnd(tester, find.text(t), 4);
        }
        expect(tester.takeException(), isNull);
        await tapAnd(tester, find.byTooltip('Indietro'));
        navigatorKey.currentState!.pushNamed('/pack', arguments: packs.first);
        await settle(tester);
        await tester.longPress(find.byType(StickerCell).first);
        await settle(tester, 4);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
