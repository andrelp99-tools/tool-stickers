// BenitoSticker: altoparlante sulle miniature degli sticker con audio.
import 'package:flutter/material.dart';
import 'package:stickers/benito/audio/sound_strings.dart';
import 'package:stickers/benito/ui/icons.dart';
import 'package:stickers/src/data/sticker.dart';

/// Vuoto se lo sticker è muto. Da mettere in uno Stack, di solito in basso a destra.
class SoundBadge extends StatelessWidget {
  final Sticker sticker;
  final double size;

  const SoundBadge(this.sticker, {super.key, this.size = 26});

  @override
  Widget build(BuildContext context) {
    if (sticker.sound == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
      child: Icon(BIcons.volume, size: size * .62, color: scheme.onPrimary, semanticLabel: SStr.hasSound),
    );
  }
}
