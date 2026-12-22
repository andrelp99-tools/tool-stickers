// BenitoSticker: audio (o link YouTube) condiviso da un'altra app.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_handler/share_handler.dart';
import 'package:stickers/benito/audio/sound_badge.dart';
import 'package:stickers/benito/audio/sound_files.dart';
import 'package:stickers/benito/audio/sound_page.dart';
import 'package:stickers/benito/audio/sound_strings.dart';
import 'package:stickers/src/globals.dart';

/// true se ci ha pensato questa funzione.
bool handleSharedSound(SharedMedia media) {
  final file = media.attachments?.firstOrNull;
  if (file != null && file.type == SharedAttachmentType.audio) {
    _whenReady((nav) => nav.push(MaterialPageRoute(builder: (_) => ChooseStickerPage(file.path))));
    return true;
  }
  final link = file == null ? youTubeLink(media.content) : null;
  if (link != null) {
    _whenReady((nav) => showYouTubeHelp(nav.context, link: link));
    return true;
  }
  return false;
}

void _whenReady(void Function(NavigatorState nav) action) => WidgetsBinding.instance.addPostFrameCallback((_) {
      final nav = navigatorKey.currentState;
      if (nav != null) action(nav);
    });

/// Sceglie lo sticker a cui dare l'audio [soundPath].
class ChooseStickerPage extends StatelessWidget {
  final String soundPath;

  const ChooseStickerPage(this.soundPath, {super.key});

  @override
  Widget build(BuildContext context) {
    final full = packs.where((p) => p.stickers.isNotEmpty).toList();
    return Scaffold(
      appBar: AppBar(title: Text(SStr.chooseSticker)),
      body: full.isEmpty
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(SStr.noStickers)))
          : CustomScrollView(
              slivers: [
                for (final pack in full) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    sliver: SliverToBoxAdapter(
                      child: Text(pack.title, style: Theme.of(context).textTheme.titleMedium),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverGrid.builder(
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 110, mainAxisSpacing: 8, crossAxisSpacing: 8),
                      itemCount: pack.stickers.length,
                      itemBuilder: (context, i) => InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () async {
                          final done = await openSoundPage(context, pack, pack.stickers[i], input: soundPath);
                          if (done && context.mounted) Navigator.of(context).pop();
                        },
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.file(File(pack.stickers[i].source)),
                            Positioned(right: 4, bottom: 4, child: SoundBadge(pack.stickers[i])),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                SliverToBoxAdapter(child: SizedBox(height: 16 + MediaQuery.of(context).padding.bottom)),
              ],
            ),
    );
  }
}
