// BenitoSticker: i pannelli dell'editor, aperti sotto il tasto toccato.
import 'package:flutter/material.dart';
import 'package:stickers/benito/strings.dart';
import 'package:stickers/benito/ui/editor_model.dart';
import 'package:stickers/benito/ui/icons.dart';
import 'package:stickers/benito/ui/theme.dart';
import 'package:stickers/benito/ui/widgets.dart';
import 'package:stickers/benito/webp_codec.dart';
import 'package:stickers/generated/intl/app_localizations.dart';
import 'package:stickers/src/fonts_api/fonts_registry.dart';
import 'package:stickers/src/globals.dart';
import 'package:stickers/src/pages/fonts_manager_page.dart';
import 'package:stickers/src/pages/fonts_search_page.dart';

const double textMin = 20, textMax = 200;

typedef TextEdit = void Function(TextItem Function(TextItem) edit, String step);
typedef ColorPicker = Future<Color?> Function();

class EditorPanel extends StatelessWidget {
  final Widget child;

  const EditorPanel({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(0, 2, 0, 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: BColors.of(context).ink, width: 2),
        ),
        child: child,
      );
}

class _Hint extends StatelessWidget {
  final String text;

  const _Hint(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(text, style: TextStyle(fontSize: 14, height: 1.4, color: BColors.of(context).mut)),
      );
}

class _Name extends StatelessWidget {
  final String text;

  const _Name(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      );
}

class _Slider extends StatelessWidget {
  final String label;
  final double value, min, max;
  final ValueChanged<double> onChanged;

  const _Slider(this.label, this.value, this.min, this.max, this.onChanged);

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Name(label),
        Semantics(
          label: label,
          child: Slider(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged),
        ),
      ]);
}

class ColorRow extends StatelessWidget {
  final Color value;
  final ValueChanged<Color> onChanged;
  final ColorPicker pick;

  const ColorRow({super.key, required this.value, required this.onChanged, required this.pick});

  @override
  Widget build(BuildContext context) {
    final c = BColors.of(context);
    // Bianco e nero per primi: sono quelli che si usano di più. L'ultimo dell'elenco
    // originale è trasparente e lì voleva dire "contagocce".
    final all = [
      Colors.white,
      Colors.black,
      for (final x in colors)
        if (x != Colors.transparent && x != Colors.white && x != Colors.black) x
    ];
    final custom = !all.any((x) => x.toARGB32() == value.toARGB32());
    Widget dot({required String label, required bool on, required VoidCallback tap, Color? fill, Widget? child}) =>
        Semantics(
          button: true,
          selected: on,
          label: label,
          child: InkResponse(
            radius: 24,
            onTap: tap,
            child: SizedBox.square(
              dimension: 44,
              child: Center(
                child: Container(
                  width: 36,
                  height: 36,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: on ? c.ink : c.line, width: on ? 3 : 2),
                  ),
                  child: DecoratedBox(
                      decoration: BoxDecoration(shape: BoxShape.circle, color: fill), child: Center(child: child)),
                ),
              ),
            ),
          ),
        );
    return SizedBox(
      height: 44,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        dot(
          label: BStr.pickFromImage,
          on: custom,
          fill: custom ? value : null,
          tap: () async {
            final picked = await pick();
            if (picked != null) onChanged(picked);
          },
          child: Icon(BIcons.colorPicker,
              size: 18, color: custom && value.computeLuminance() < .4 ? Colors.white : (custom ? benitoDark : c.ink)),
        ),
        for (final x in all)
          dot(
              label: '${BStr.color} #${x.toARGB32().toRadixString(16).substring(2)}',
              on: x.toARGB32() == value.toARGB32(),
              fill: x,
              tap: () => onChanged(x)),
      ]),
    );
  }
}

class CropPanel extends StatelessWidget {
  final bool whole, free;
  final double? ratio;
  final VoidCallback onWhole, onFree;
  final ValueChanged<double> onRatio;

  const CropPanel({
    super.key,
    required this.whole,
    required this.free,
    required this.ratio,
    required this.onWhole,
    required this.onFree,
    required this.onRatio,
  });

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Segments<String>(
          options: [
            ('whole', BStr.cropWhole),
            ('free', BStr.cropFree),
            for (final (name, _) in cropRatios) (name, name),
          ],
          value: ratio != null
              ? cropRatios.firstWhere((r) => r.$2 == ratio).$1
              : whole
                  ? 'whole'
                  : free
                      ? 'free'
                      : null,
          onChanged: (v) => switch (v) {
            'whole' => onWhole(),
            'free' => onFree(),
            _ => onRatio(cropRatios.firstWhere((r) => r.$1 == v).$2),
          },
        ),
        _Hint(BStr.cropHint),
      ]);
}

class TrimPanel extends StatelessWidget {
  final double from, to, total;

  /// inizio, fine, punto da mostrare (tutto in millisecondi)
  final void Function(double from, double to, double at) onChanged;

  const TrimPanel({super.key, required this.from, required this.to, required this.total, required this.onChanged});

  static const _shortest = 300.0;

  void _changed(RangeValues v) {
    final byStart = v.start != from;
    var a = v.start, b = v.end;
    final least = total < _shortest ? total : _shortest;
    if (byStart) {
      a = a.clamp(0, total - least);
      b = b.clamp(a + least, a + maxAnimationMs).clamp(0, total);
    } else {
      b = b.clamp(least, total);
      a = a.clamp(b - maxAnimationMs, b - least).clamp(0, total);
    }
    onChanged(a, b, byStart ? a : (b - 600).clamp(a, b));
  }

  @override
  Widget build(BuildContext context) {
    final comma = Localizations.localeOf(context).languageCode != 'en';
    String s(double ms) {
      final t = (ms / 1000).toStringAsFixed(1);
      return '${comma ? t.replaceAll('.', ',') : t} s';
    }

    const strong = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text('${BStr.start} ${s(from)}', style: strong),
        Text(s(to - from), style: displayStyle(19, color: BColors.of(context).ink)),
        Text('${BStr.end} ${s(to)}', style: strong),
      ]),
      RangeSlider(
        values: RangeValues(from.clamp(0, total), to.clamp(0, total)),
        max: total,
        semanticFormatterCallback: s,
        onChanged: _changed,
      ),
      _Hint(BStr.trimHint),
    ]);
  }
}

class DrawPanel extends StatelessWidget {
  final Color color;
  final double width;
  final ValueChanged<Color> onColor;
  final ValueChanged<double> onWidth;
  final ColorPicker pickColor;

  const DrawPanel(
      {super.key,
      required this.color,
      required this.width,
      required this.onColor,
      required this.onWidth,
      required this.pickColor});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ColorRow(value: color, onChanged: onColor, pick: pickColor),
        _Slider(BStr.thickness, width, 4, 80, onWidth),
        _Hint(BStr.drawHint),
      ]);
}

class TextPanel extends StatefulWidget {
  final TextEditingController controller;

  /// La scritta scelta, null se se ne sta per creare una
  final TextItem? item;
  final TextItem style;
  final ValueChanged<String> onWrite;
  final TextEdit onEdit;
  final VoidCallback onAnother, onRemove;
  final ColorPicker pickColor;

  const TextPanel({
    super.key,
    required this.controller,
    required this.item,
    required this.style,
    required this.onWrite,
    required this.onEdit,
    required this.onAnother,
    required this.onRemove,
    required this.pickColor,
  });

  @override
  State<TextPanel> createState() => _TextPanelState();
}

class _TextPanelState extends State<TextPanel> {
  Future<void> _moreFonts() async {
    if (!settingsController.googleFonts) {
      final ok = await showDialog<bool>(context: context, builder: (_) => const GoogleFontsConfirmationDialog());
      if (ok != true) return;
    }
    if (!mounted) return;
    final before = FontsRegistry.fontCount;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FontsSearchPage()));
    if (!mounted) return;
    if (FontsRegistry.fontCount > before) {
      final family = FontsRegistry.at(FontsRegistry.fontCount - 1).family;
      widget.onEdit((t) => t.copyWith(font: family), 'font');
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = BColors.of(context);
    final t = widget.style;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: widget.controller,
        onChanged: widget.onWrite,
        minLines: 1,
        maxLines: 3,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: BStr.writeHere),
      ),
      if (widget.item != null)
        Wrap(spacing: 4, children: [
          TextButton(onPressed: widget.onAnother, child: Text(BStr.addText)),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: c.red),
            onPressed: widget.onRemove,
            child: Text(BStr.removeText),
          ),
        ]),
      const SizedBox(height: 10),
      SizedBox(
        height: 48,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (var i = 0; i < FontsRegistry.fontCount; i++) _font(FontsRegistry.at(i), t.font),
          TextButton(onPressed: _moreFonts, child: Text(BStr.moreFonts)),
        ]),
      ),
      _Name(BStr.color),
      ColorRow(
          value: t.color,
          pick: widget.pickColor,
          onChanged: (x) => widget.onEdit((t) => t.copyWith(color: x), 'color')),
      _Slider(BStr.size, t.size, textMin, textMax,
          (v) => widget.onEdit((t) => t.copyWith(size: v), 'size')),
      _Slider(BStr.outline, t.outlineWidth, 0, 40,
          (v) => widget.onEdit((t) => t.copyWith(outlineWidth: v), 'outline')),
      if (t.outlineWidth > 0) ...[
        _Name(BStr.outlineColor),
        ColorRow(
            value: t.outline,
            pick: widget.pickColor,
            onChanged: (x) => widget.onEdit((t) => t.copyWith(outline: x), 'outlineColor')),
      ],
      _Hint(BStr.textHint),
    ]);
  }

  Widget _font(FontsRegistryEntry f, String current) {
    final c = BColors.of(context);
    final on = f.family == current;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? c.btn : c.soft,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => widget.onEdit((t) => t.copyWith(font: f.family), 'font'),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              child: Text(f.display ?? f.family,
                  style: TextStyle(
                      fontFamily: f.family, fontSize: 18 * f.sizeMultiplier, color: on ? c.onBtn : c.ink)),
            ),
          ),
        ),
      ),
    );
  }
}

/// null se vanno bene: da 1 a 3, solo emoji (le vuole così WhatsApp).
String? emojiProblem(BuildContext context, String value) {
  final l = AppLocalizations.of(context)!;
  final chars = value.characters;
  if (chars.isEmpty) return l.pleaseProvideAtLeastOneEmoji;
  if (chars.length > 3) return l.pleaseProvideAtmost3Emojis;
  final emoji =
      RegExp(r'(\u00a9|\u00ae|[\u2000-\u3300]|\ud83c[\ud000-\udfff]|\ud83d[\ud000-\udfff]|\ud83e[\ud000-\udfff])');
  return chars.every(emoji.hasMatch) ? null : l.pleaseEnterOnlyEmojis;
}

class EmojiPanel extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const EmojiPanel({super.key, required this.controller, required this.onChanged});

  static const _common = ['❤', '😂', '😍', '👍', '😭', '😡', '🎉', '🙏', '🤔', '🔥', '😘', '👋'];

  void _toggle(String e) {
    final now = controller.text.characters.toList();
    if (!now.remove(e)) {
      if (now.length >= 3) now.removeAt(0);
      now.add(e);
    }
    controller.text = now.join();
    onChanged(controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final c = BColors.of(context);
    final now = controller.text.characters;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(BStr.emojiLabel, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      TextField(
        controller: controller,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 24),
        decoration: InputDecoration(errorText: emojiProblem(context, controller.text), errorMaxLines: 2),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final e in _common)
          Semantics(
            button: true,
            selected: now.contains(e),
            child: Material(
              color: now.contains(e) ? c.line : c.soft,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _toggle(e),
                child: SizedBox.square(
                    dimension: 44, child: Center(child: Text(e, style: const TextStyle(fontSize: 22)))),
              ),
            ),
          ),
      ]),
      _Hint(BStr.emojiHint),
    ]);
  }
}
