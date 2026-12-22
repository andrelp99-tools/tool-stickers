// BenitoSticker: "Aggiungi sticker", un solo posto per tutte le fonti.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:stickers/benito/strings.dart';
import 'package:stickers/benito/tiktok/tiktok_page.dart';
import 'package:stickers/benito/ui/editor_page.dart';
import 'package:stickers/benito/ui/icons.dart';
import 'package:stickers/benito/ui/pack_sheets.dart';
import 'package:stickers/benito/ui/theme.dart';
import 'package:stickers/benito/ui/widgets.dart';
import 'package:stickers/benito/whatsapp_received.dart';
import 'package:stickers/generated/intl/app_localizations.dart';
import 'package:stickers/src/data/load_store.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/dialogs/error_dialog.dart';
import 'package:stickers/src/globals.dart';

enum _Source { photo, video, whatsapp, folder, tiktok, file, empty }

Future<void> showAddSheet(BuildContext context) async {
  const p = PackColors.palette;
  final source = await showBSheet<_Source>(context, BStr.addStickers, (sheet) {
    Widget row(_Source s, IconData icon, String title, String subtitle, PackColor tint, {Widget? trailing}) =>
        SheetRow(icon, title,
            subtitle: subtitle, tint: tint, trailing: trailing, onTap: () => Navigator.of(sheet).pop(s));
    return Column(children: [
      row(_Source.photo, BIcons.photo, BStr.srcPhoto, BStr.srcPhotoDesc, p[0]),
      row(_Source.video, BIcons.movie, BStr.srcVideo, BStr.srcVideoDesc, p[2]),
      row(_Source.whatsapp, BIcons.brandWhatsapp, BStr.srcWa, BStr.srcWaDesc, p[5],
          trailing: BIconButton(BIcons.folderOpen, BStr.changeFolder,
              onTap: () => Navigator.of(sheet).pop(_Source.folder))),
      row(_Source.tiktok, BIcons.brandTiktok, BStr.srcTikTok, BStr.srcTikTokDesc, p[3]),
      row(_Source.file, BIcons.fileZip, BStr.srcFile, '.zip, .wastickers, .stickify', p[1]),
      row(_Source.empty, BIcons.folderPlus, BStr.srcEmpty, BStr.srcEmptyDesc, p[6]),
    ]);
  });
  if (source == null || !context.mounted) return;
  switch (source) {
    case _Source.photo:
      await addFromGallery(context, video: false);
    case _Source.video:
      await addFromGallery(context, video: true);
    case _Source.whatsapp:
      await openWhatsAppReceivedImport(context);
    case _Source.folder:
      await openWhatsAppReceivedImport(context, forcePick: true);
    case _Source.tiktok:
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TikTokImportPage()));
    case _Source.file:
      await _importFiles(context);
    case _Source.empty:
      final pack = await showNewPackSheet(context);
      if (pack != null && context.mounted) await Navigator.of(context).pushNamed('/pack', arguments: pack);
  }
  homeState?.update();
}

/// Foto o video dalla galleria, poi l'editor. Senza [pack] si sceglie dentro l'editor
/// e, dopo il salvataggio, si apre il pacchetto.
Future<void> addFromGallery(BuildContext context, {required bool video, StickerPack? pack}) async {
  try {
    final picker = ImagePicker();
    final file = video
        ? await picker.pickVideo(source: ImageSource.gallery)
        : await picker.pickImage(source: ImageSource.gallery);
    if (file == null || !context.mounted) return;
    final saved = await openNewStickerEditor(context, file.path, video: video, pack: pack);
    if (saved != null && pack == null && context.mounted) {
      await Navigator.of(context).pushNamed('/pack', arguments: saved);
    }
  } on Exception catch (e) {
    if (!context.mounted) return;
    showDialog(
      context: context,
      builder: (context) =>
          ErrorDialog(title: AppLocalizations.of(context)!.couldntLoadMedia, message: e.toString()),
    );
  }
}

Future<void> _importFiles(BuildContext context) async {
  final result = await FilePicker.platform.pickFiles(
      type: FileType.any, allowMultiple: true, dialogTitle: AppLocalizations.of(context)!.selectPack);
  if (result == null) return;
  // importPack cancella la cartella del file scelto: prima li copio tutti fuori da lì
  final files = <File>[];
  for (final f in result.files) {
    final dir = await Directory.systemTemp.createTemp('benito_import_');
    files.add(await File(f.path!).copy('${dir.path}/${f.name}'));
  }
  try {
    await FilePicker.platform.clearTemporaryFiles();
  } catch (_) {}
  for (final f in files) {
    try {
      await importPack(f);
      homeState?.update();
    } catch (e, st) {
      debugPrint('$e\n$st');
      if (!context.mounted) return;
      showDialog(
        context: context,
        builder: (context) => ErrorDialog(
            title: AppLocalizations.of(context)!.couldntImportPack, message: AppLocalizations.of(context)!.checkPack),
      );
    }
  }
}
