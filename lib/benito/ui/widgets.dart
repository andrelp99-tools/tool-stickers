// BenitoSticker: pezzi comuni delle schermate (pulsanti, tasti, fogli, miniature, avvisi).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:stickers/benito/strings.dart';
import 'package:stickers/benito/ui/icons.dart';
import 'package:stickers/benito/ui/theme.dart';
import 'package:stickers/src/data/sticker.dart';

/// Superficie che si abbassa quando la premi.
class _Ledge extends StatefulWidget {
  final VoidCallback? onTap;
  final Color color, edge;
  final double depth, radius;
  final bool pressed;
  final Widget child;

  const _Ledge({
    required this.onTap,
    required this.color,
    required this.edge,
    required this.depth,
    required this.radius,
    required this.child,
    this.pressed = false,
  });

  @override
  State<_Ledge> createState() => _LedgeState();
}

class _LedgeState extends State<_Ledge> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final low = _down || widget.pressed;
    final still = MediaQuery.disableAnimationsOf(context);
    return Padding(
      padding: EdgeInsets.only(bottom: widget.depth),
      child: AnimatedContainer(
        duration: Duration(milliseconds: still ? 0 : 100),
        transform: Matrix4.translationValues(0, low ? widget.depth : 0, 0),
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: BorderRadius.circular(widget.radius),
          boxShadow: [BoxShadow(color: widget.edge, offset: Offset(0, low ? 0 : widget.depth))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(widget.radius),
            onTap: widget.onTap,
            onHighlightChanged: (v) => setState(() => _down = v),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Pulsante principale, uno solo per schermata.
class BigButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;

  const BigButton(this.label, {super.key, this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = BColors.of(context);
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Opacity(
        opacity: onTap == null ? .4 : 1,
        child: _Ledge(
          onTap: onTap,
          color: c.btn,
          edge: c.btnEdge,
          depth: 4,
          radius: 15,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, color: c.onBtn), const SizedBox(width: 10)],
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: c.onBtn, height: 1.2),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tasto quadrato di un'azione: icona e nome.
class ToolTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool danger, open, active, busy;
  final PackColor? tint;

  const ToolTile(
    this.icon,
    this.label, {
    super.key,
    this.onTap,
    this.danger = false,
    this.open = false,
    this.active = false,
    this.busy = false,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    final c = BColors.of(context);
    final on = (open || active) && tint != null;
    final fg = on ? tint!.on : (danger ? c.red : c.ink);
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: open || active,
      child: Opacity(
        opacity: onTap == null && !busy ? .42 : 1,
        child: _Ledge(
          onTap: onTap,
          pressed: open,
          color: on ? tint!.color : c.soft,
          edge: c.edge,
          depth: 3,
          radius: 14,
          child: SizedBox(
            height: 80,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox.square(
                        dimension: 24,
                        child: busy
                            ? CircularProgressIndicator(strokeWidth: 2.5, color: fg)
                            : Icon(icon, size: 24, color: fg),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, height: 1.15, fontWeight: FontWeight.w500, color: fg),
                      ),
                    ],
                  ),
                ),
                if (active)
                  Positioned(
                    right: 9,
                    top: 9,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tasti in righe da [columns], tutti larghi uguale.
class TileGrid extends StatelessWidget {
  final int columns;
  final List<Widget> tiles;

  /// Pannello da aprire sotto la riga che contiene il tasto [openIndex]
  final int? openIndex;
  final Widget? panel;

  const TileGrid({super.key, required this.columns, required this.tiles, this.openIndex, this.panel});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += columns) {
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var j = i; j < i + columns; j++) ...[
              if (j > i) const SizedBox(width: 8),
              Expanded(child: j < tiles.length ? tiles[j] : const SizedBox()),
            ]
          ],
        ),
      ));
      if (panel != null && openIndex != null && openIndex! >= i && openIndex! < i + columns) rows.add(panel!);
    }
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

/// Scelta singola a pastiglie, scorre di lato se non ci sta.
class Segments<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T? value;
  final ValueChanged<T> onChanged;

  const Segments({super.key, required this.options, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = BColors.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (v, label) in options)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Semantics(
                button: true,
                selected: v == value,
                child: Material(
                  color: v == value ? c.btn : c.soft,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => onChanged(v),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      alignment: Alignment.center,
                      child: Text(label,
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600, color: v == value ? c.onBtn : c.ink)),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Pulsante di sole icone, 44 punti, del colore di quello che ha intorno.
class BIconButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  const BIconButton(this.icon, this.label, {super.key, this.onTap, this.color});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: label,
        onPressed: onTap,
        icon: Icon(icon),
        color: color,
        disabledColor: color?.withValues(alpha: .35),
        style: IconButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
      );
}

/// Barra fissa in basso.
class FootBar extends StatelessWidget {
  final Widget child;

  const FootBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final c = BColors.of(context);
    return Container(
      decoration: BoxDecoration(color: c.bg, border: Border(top: BorderSide(color: c.line, width: 2))),
      child: SafeArea(
        top: false,
        child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), child: child),
      ),
    );
  }
}

/// Miniatura di uno sticker. Decodifica alla grandezza che serve, non a 512.
class StickerThumb extends StatelessWidget {
  final Sticker sticker;
  final double size;

  const StickerThumb(this.sticker, {super.key, required this.size});

  @override
  Widget build(BuildContext context) {
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return SizedBox.square(
      dimension: size,
      child: Image.file(
        File(sticker.source),
        cacheWidth: px,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => const Icon(BIcons.photo),
      ),
    );
  }
}

/// Casella con sticker e, durante la scelta, il segno di spunta.
class StickerCell extends StatelessWidget {
  final Widget child;
  final String label;

  /// null = non si sta scegliendo
  final bool? selected;
  final VoidCallback? onTap, onLongPress;

  const StickerCell({super.key, required this.child, required this.label, this.selected, this.onTap, this.onLongPress});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      selected: selected ?? false,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: selected == true ? const Color(0x66FFFFFF) : null,
                borderRadius: BorderRadius.circular(14),
              ),
              child: child,
            ),
            if (selected != null)
              Positioned(
                right: -5,
                top: -5,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: selected! ? benitoDark : Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: benitoDark, width: 2),
                  ),
                  child: selected! ? const Icon(BIcons.check, size: 16, color: Colors.white) : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Riquadro tratteggiato con il più, per aggiungere.
class AddCell extends StatelessWidget {
  final VoidCallback onTap;
  final Color color;

  const AddCell({super.key, required this.onTap, required this.color});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: BStr.addStickers,
        child: CustomPaint(
          painter: _DashPainter(color),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Center(child: Icon(BIcons.plus, color: color)),
            ),
          ),
        ),
      );
}

class _DashPainter extends CustomPainter {
  final Color color;

  _DashPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(1), const Radius.circular(16)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 10) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// Quadretti dietro uno sticker trasparente.
class BenitoChecker extends CustomPainter {
  const BenitoChecker();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final p = Paint()..color = const Color(0xFFE2E2E6);
    final s = size.width / 24;
    for (var y = 0; y < 24; y++) {
      for (var x = y & 1; x < 24; x += 2) {
        canvas.drawRect(Rect.fromLTWH(x * s, y * s, s, s), p);
      }
    }
  }

  @override
  bool shouldRepaint(BenitoChecker old) => false;
}

/// Foglio dal basso con titolo e chiusura.
Future<T?> showBSheet<T>(BuildContext context, String title, WidgetBuilder builder) {
  ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheet) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 56,
                child: Row(children: [
                  Expanded(child: Text(title, style: displayStyle(24, color: BColors.of(sheet).ink))),
                  BIconButton(BIcons.x, BStr.close, onTap: () => Navigator.of(sheet).pop()),
                ]),
              ),
              builder(sheet),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Riga di un foglio: quadrato colorato con icona, nome e spiegazione.
class SheetRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final PackColor? tint;
  final Widget? trailing;
  final VoidCallback onTap;

  const SheetRow(this.icon, this.title, {super.key, this.subtitle, this.tint, this.trailing, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = BColors.of(context);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration:
                  BoxDecoration(color: tint?.color ?? c.soft, borderRadius: BorderRadius.circular(15)),
              child: Icon(icon, color: tint?.on ?? c.ink),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                if (subtitle != null)
                  Text(subtitle!, style: TextStyle(fontSize: 14, height: 1.3, color: c.mut)),
              ]),
            ),
            if (trailing != null) trailing!,
          ]),
        ),
      ),
    );
  }
}

/// Avviso in basso, con "Annulla" se si può tornare indietro.
void showToast(ScaffoldMessengerState? messenger, String text, {Future<void> Function()? onUndo}) {
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text),
      duration: Duration(seconds: onUndo == null ? 3 : 6),
      persist: false,
      action: onUndo == null
          ? null
          : SnackBarAction(
              label: BStr.undo,
              onPressed: () async {
                await onUndo();
                showToast(messenger, BStr.undone);
              },
            ),
    ));
}
