// BenitoSticker: fogli per scegliere un pacchetto, crearlo, cambiargli nome e icona.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:stickers/benito/pack_importer.dart';
import 'package:stickers/benito/strings.dart';
import 'package:stickers/benito/ui/editor_page.dart';
import 'package:stickers/benito/ui/icons.dart';
import 'package:stickers/benito/ui/theme.dart';
import 'package:stickers/benito/ui/widgets.dart';
import 'package:stickers/generated/intl/app_localizations.dart';
import 'package:stickers/src/data/load_store.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/globals.dart';
import 'package:stickers/src/util.dart';

Widget _packSquare(StickerPack p) {
  final pc = PackColors.of(p);
  return Container(
    width: 52,
    height: 52,
    padding: const EdgeInsets.all(5),
    decoration: BoxDecoration(color: pc.color, borderRadius: BorderRadius.circular(15)),
    child: p.stickers.isEmpty ? Icon(BIcons.photo, color: pc.on) : StickerThumb(p.stickers.first, size: 42),
  );
}

/// Scelta del pacchetto di destinazione. Mostra solo quelli dello stesso tipo:
/// WhatsApp non mescola sticker fissi e animati.
/// [allowFull]: chi divide da solo l'eccesso in "Nome 2" può scegliere anche un pacchetto pieno.
Future<StickerPack?> pickPack(
  BuildContext context,
  String title, {
  required bool animated,
  StickerPack? exclude,
  bool allowFull = true,
}) async {
  final list = [
    for (final p in packs)
      if (p != exclude && p.animated == animated && (allowFull || p.stickers.length < maxStickersPerPack)) p
  ];
  final choice = await showBSheet<Object>(
    context,
    title,
    (sheet) => Column(
      children: [
        for (final p in list)
          _PackRow(p, onTap: () => Navigator.of(sheet).pop(p)),
        SheetRow(BIcons.plus, BStr.newPack, onTap: () => Navigator.of(sheet).pop('new')),
      ],
    ),
  );
  if (choice is StickerPack) return choice;
  if (choice == null || !context.mounted) return null;
  return showNewPackSheet(context, animated: animated);
}

/// Dove mettere gli sticker importati: [StickerPack] scelto, o null per "in automatico".
Future<({StickerPack? pack})?> showTargetSheet(BuildContext context, {required String auto}) async =>
    showBSheet<({StickerPack? pack})>(
      context,
      BStr.addToTitle,
      (sheet) => Column(children: [
        SheetRow(BIcons.copyPlus, BStr.autoPack(auto),
            subtitle: BStr.autoPackDesc, onTap: () => Navigator.of(sheet).pop((pack: null))),
        for (final p in packs) _PackRow(p, onTap: () => Navigator.of(sheet).pop((pack: p))),
      ]),
    );

class _PackRow extends StatelessWidget {
  final StickerPack pack;
  final VoidCallback onTap;

  const _PackRow(this.pack, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = BColors.of(context);
    final full = pack.stickers.length >= maxStickersPerPack;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          _packSquare(pack),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(pack.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              Text('${BStr.countOf30(pack.stickers.length, pack.animated)}${full ? ', ${BStr.full}' : ''}',
                  style: TextStyle(fontSize: 14, color: c.mut)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Pacchetto vuoto. Con [animated] il tipo è già deciso, altrimenti lo si sceglie.
Future<StickerPack?> showNewPackSheet(BuildContext context, {bool? animated}) => showBSheet<StickerPack>(
      context,
      animated == null ? BStr.srcEmpty : BStr.newPack,
      (_) => _PackForm(animated: animated),
    );

/// Nome, autore, icona e dati facoltativi di [pack].
Future<void> showPackDetails(BuildContext context, StickerPack pack) =>
    showBSheet<void>(context, BStr.nameAndIcon, (_) => _PackForm(pack: pack));

class _PackForm extends StatefulWidget {
  final StickerPack? pack;
  final bool? animated;

  const _PackForm({this.pack, this.animated});

  @override
  State<_PackForm> createState() => _PackFormState();
}

class _PackFormState extends State<_PackForm> {
  final _form = GlobalKey<FormState>();
  late final StickerPack? pack = widget.pack;
  late final _name = TextEditingController(text: pack?.title ?? '');
  late final _author = TextEditingController(
      text: pack?.author ??
          (settingsController.defaultAuthor.isEmpty ? 'BenitoSticker' : settingsController.defaultAuthor));
  late final _site = TextEditingController(text: pack?.publisherWebsite ?? '');
  late final _privacy = TextEditingController(text: pack?.privacyPolicyWebsite ?? '');
  late final _licence = TextEditingController(text: pack?.licenseAgreementWebsite ?? '');
  late bool _animated = widget.animated ?? false;
  bool _more = false;
  String? _icon;

  @override
  void dispose() {
    for (final c in [_name, _author, _site, _privacy, _licence]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final p = pack;
    if (p == null) {
      final created = StickerPack(_name.text.trim(), _author.text.trim(),
          'pack_${DateTime.now().microsecondsSinceEpoch}', [], '0', _animated);
      packs.add(created);
      savePacks(packs);
      homeState?.update();
      Navigator.of(context).pop(created);
      return;
    }
    p
      ..title = _name.text.trim()
      ..author = _author.text.trim()
      ..publisherWebsite = _site.text
      ..privacyPolicyWebsite = _privacy.text
      ..licenseAgreementWebsite = _licence.text;
    if (_icon != null) p.setTray(_icon!);
    p.onEdit();
    savePacks(packs);
    homeState?.update();
    Navigator.of(context).pop();
  }

  Future<void> _iconFromPhoto() async {
    final image = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (image == null || !mounted) return;
    await openTrayEditor(context, pack!, image.path);
    if (mounted) setState(() => _icon = null);
  }

  Widget _field(String label, TextEditingController controller,
          {String? Function(String?)? validator, bool url = false, bool focus = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Label(label),
          Semantics(
            label: label,
            child: TextFormField(
              controller: controller,
              validator: validator,
              autofocus: focus,
              textCapitalization: url ? TextCapitalization.none : TextCapitalization.sentences,
              keyboardType: url ? TextInputType.url : null,
            ),
          ),
        ]),
      );

  String? _url(String? v) =>
      v == null || v.isEmpty || isValidURL(v) ? null : AppLocalizations.of(context)!.pleaseEnterAValidUrl;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final p = pack;
    return Form(
      key: _form,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _field(BStr.name, _name, validator: (v) => titleValidator(v?.trim(), context), focus: p == null),
        _field(BStr.author, _author, validator: (v) => authorValidator(v?.trim(), context)),
        if (p == null && widget.animated == null) ...[
          _Label(BStr.type),
          Segments(
            options: [(false, BStr.statics), (true, BStr.animateds)],
            value: _animated,
            onChanged: (v) => setState(() => _animated = v),
          ),
          const SizedBox(height: 18),
        ],
        if (p != null) ...[_Label(BStr.icon), _iconGrid(p), const SizedBox(height: 10)],
        if (p != null && !_more)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => setState(() => _more = true), child: Text(BStr.moreFields)),
          ),
        if (_more) ...[
          _field(l.publisherWebsite, _site, validator: _url, url: true),
          _field(l.privacyPolicyWebsite, _privacy, validator: _url, url: true),
          _field(l.licenseAgreementWebsite, _licence, validator: _url, url: true),
        ],
        const SizedBox(height: 6),
        BigButton(p == null ? BStr.create : BStr.save, onTap: _save),
      ]),
    );
  }

  /// Icona attuale (se diversa dal primo sticker), poi gli sticker del pacchetto, poi una foto.
  Widget _iconGrid(StickerPack p) {
    final c = BColors.of(context);
    final tray = p.trayIcon != null && File(p.trayIcon!).existsSync() ? p.trayIcon : null;
    final current = _icon ?? tray ?? p.stickers.firstOrNull?.source;
    final sources = [if (tray != null) tray, for (final s in p.stickers) s.source];
    return SizedBox(
      height: 64,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _iconCell(
            onTap: _iconFromPhoto,
            label: BStr.iconFromPhoto,
            selected: false,
            child: Icon(BIcons.photo, color: c.ink),
          ),
          for (final s in sources)
            _iconCell(
              onTap: () => setState(() => _icon = s),
              label: BStr.icon,
              selected: s == current,
              child: Image.file(File(s), cacheWidth: 160, fit: BoxFit.contain),
            ),
        ],
      ),
    );
  }

  Widget _iconCell(
      {required VoidCallback onTap, required String label, required bool selected, required Widget child}) {
    final c = BColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            width: 64,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: c.soft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? c.ink : c.soft, width: 3),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;

  const _Label(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      );
}
