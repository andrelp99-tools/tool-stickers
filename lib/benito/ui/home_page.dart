// BenitoSticker: casa. Una fascia colorata per pacchetto, si tocca per aprirlo.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:stickers/benito/strings.dart';
import 'package:stickers/benito/ui/add_sheet.dart';
import 'package:stickers/benito/ui/icons.dart';
import 'package:stickers/benito/ui/theme.dart';
import 'package:stickers/benito/ui/widgets.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/globals.dart';

class BenitoHomePage extends StatefulWidget {
  const BenitoHomePage({super.key});

  @override
  State<BenitoHomePage> createState() => _BenitoHomePageState();
}

class _BenitoHomePageState extends State<BenitoHomePage> with WidgetsBindingObserver implements HomeUpdater {
  bool _finding = false;
  bool? _animated;
  final _query = TextEditingController();

  @override
  void initState() {
    super.initState();
    homeState = this;
    WidgetsBinding.instance.addObserver(this);
    WaStatus.instance.refresh(packs);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (homeState == this) homeState = null;
    _query.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) WaStatus.instance.refresh(packs);
  }

  @override
  void update() {
    if (mounted) setState(() {});
  }

  void _toggleFind() => setState(() {
        _finding = !_finding;
        if (!_finding) {
          _query.clear();
          _animated = null;
        }
      });

  @override
  Widget build(BuildContext context) {
    final c = BColors.of(context);
    final q = _query.text.trim().toLowerCase();
    final shown = [
      for (final p in packs)
        if ((_animated == null || p.animated == _animated) && p.title.toLowerCase().contains(q)) p
    ];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(children: [
              Expanded(child: Text('BenitoSticker', style: displayStyle(27, color: c.ink))),
              if (packs.isNotEmpty)
                BIconButton(_finding ? BIcons.x : BIcons.search, _finding ? BStr.close : BStr.findPack,
                    onTap: _toggleFind),
              BIconButton(BIcons.settings, BStr.settings,
                  onTap: () => Navigator.of(context).pushNamed('/settings')),
            ]),
          ),
          if (_finding)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TextField(
                  controller: _query,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(hintText: BStr.packNameHint),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                Segments<bool?>(
                  options: [(null, BStr.all), (false, BStr.statics), (true, BStr.animateds)],
                  value: _animated,
                  onChanged: (v) => setState(() => _animated = v),
                ),
              ]),
            ),
          Expanded(
            child: packs.isEmpty
                ? _Message(BStr.homeEmpty, BStr.homeEmptyDesc)
                : shown.isEmpty
                    ? _Message(BStr.noPackFound, null)
                    : ListenableBuilder(
                        listenable: WaStatus.instance,
                        builder: (context, _) => ListView.builder(
                          padding: EdgeInsets.zero,
                          itemCount: shown.length,
                          itemBuilder: (context, i) => _Band(
                            shown[i],
                            onTap: () => Navigator.of(context)
                                .pushNamed('/pack', arguments: shown[i])
                                .then((_) => update()),
                          ),
                        ),
                      ),
          ),
        ]),
      ),
      bottomNavigationBar: FootBar(
        child: BigButton(BStr.addStickers, icon: BIcons.plus, onTap: () => showAddSheet(context)),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final String title;
  final String? text;

  const _Message(this.title, this.text);

  @override
  Widget build(BuildContext context) {
    final c = BColors.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 32, 16, 32),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: displayStyle(27, color: c.ink)),
        if (text != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(text!, style: TextStyle(fontSize: 16, height: 1.45, color: c.mut)),
          ),
      ]),
    );
  }
}

class _Band extends StatelessWidget {
  final StickerPack pack;
  final VoidCallback onTap;

  const _Band(this.pack, {required this.onTap});

  static const _tilt = [-.05, .035, -.02, .055];

  @override
  Widget build(BuildContext context) {
    final pc = PackColors.of(pack);
    final n = pack.stickers.length;
    final meta = [
      n == 0 ? BStr.emptyPack : '$n${pack.animated ? ' ${BStr.animatedSuffix}' : ''}',
      if (WaStatus.instance.isAdded(pack)) BStr.inWhatsApp,
    ].join(', ');
    return Semantics(
      button: true,
      label: '${pack.title}, $meta',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: pc.color,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 16, 0, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(pack.title,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: displayStyle(27, color: pc.on)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 3, 16, 0),
                child: Text(meta, style: TextStyle(fontSize: 15, color: pc.on)),
              ),
              if (n > 0)
                SizedBox(
                  height: 92,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    itemCount: min(n, 8),
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, i) => Transform.rotate(
                      angle: _tilt[i % _tilt.length],
                      child: StickerThumb(pack.stickers[i], size: 78),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
