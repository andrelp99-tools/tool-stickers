// BenitoSticker: colori, caratteri e tema dell'app. Stessa famiglia di BenitoTools:
// fondo bianco o quasi nero, un colore pieno per pacchetto, pulsanti neri "a gradino".
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/globals.dart';

const Color benitoDark = Color(0xFF17171B);
const String displayFont = 'Gabarito';

/// Colori di servizio, diversi tra chiaro e scuro.
class BColors {
  final Color bg, ink, mut, soft, line, edge, btn, onBtn, btnEdge, red;

  const BColors._({
    required this.bg,
    required this.ink,
    required this.mut,
    required this.soft,
    required this.line,
    required this.edge,
    required this.btn,
    required this.onBtn,
    required this.btnEdge,
    required this.red,
  });

  static const light = BColors._(
    bg: Color(0xFFFFFFFF),
    ink: benitoDark,
    mut: Color(0xFF5D5D68),
    soft: Color(0xFFF1F1F4),
    line: Color(0xFFDCDCE2),
    edge: Color(0xFFC9C9D2),
    btn: benitoDark,
    onBtn: Color(0xFFFFFFFF),
    btnEdge: Color(0xFF6A6A75),
    red: Color(0xFFC4271B),
  );

  static const dark = BColors._(
    bg: Color(0xFF131316),
    ink: Color(0xFFF4F4F6),
    mut: Color(0xFFA9A9B6),
    soft: Color(0xFF24242B),
    line: Color(0xFF3A3A44),
    edge: Color(0xFF08080A),
    btn: Color(0xFFF4F4F6),
    onBtn: Color(0xFF131316),
    btnEdge: Color(0xFF8E8E9A),
    red: Color(0xFFFF8A7C),
  );

  static BColors of(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? dark : light;
}

TextStyle displayStyle(double size, {Color? color, FontWeight weight = FontWeight.w800}) =>
    TextStyle(fontFamily: displayFont, fontSize: size, fontWeight: weight, height: 1.08, letterSpacing: -.2, color: color);

ThemeData benitoTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? BColors.dark : BColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.btn,
    onPrimary: c.onBtn,
    primaryContainer: c.soft,
    onPrimaryContainer: c.ink,
    secondary: c.btn,
    onSecondary: c.onBtn,
    secondaryContainer: c.soft,
    onSecondaryContainer: c.ink,
    error: c.red,
    onError: c.bg,
    surface: c.bg,
    onSurface: c.ink,
    onSurfaceVariant: c.mut,
    surfaceContainerLowest: c.bg,
    surfaceContainerLow: c.bg,
    surfaceContainer: c.bg,
    surfaceContainerHigh: c.bg,
    surfaceContainerHighest: c.soft,
    outline: c.mut,
    outlineVariant: c.line,
    surfaceTint: Colors.transparent,
  );
  final base = ThemeData(colorScheme: scheme, fontFamily: 'Onest');
  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const label = TextStyle(fontFamily: 'Onest', fontWeight: FontWeight.w600, fontSize: 15);
  final button = ButtonStyle(
    shape: WidgetStatePropertyAll(rounded),
    textStyle: const WidgetStatePropertyAll(label),
    minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
  );
  return base.copyWith(
    scaffoldBackgroundColor: c.bg,
    dividerTheme: DividerThemeData(color: c.line, thickness: 2),
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      foregroundColor: c.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: displayStyle(24, color: c.ink),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: displayStyle(24, color: c.ink),
    ),
    filledButtonTheme: FilledButtonThemeData(style: button),
    elevatedButtonTheme: ElevatedButtonThemeData(style: button),
    outlinedButtonTheme: OutlinedButtonThemeData(style: button),
    textButtonTheme: TextButtonThemeData(style: button),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.btn,
      foregroundColor: c.onBtn,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: benitoDark,
      contentTextStyle: const TextStyle(fontFamily: 'Onest', fontSize: 15, color: Colors.white),
      actionTextColor: Colors.white,
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: const BorderSide(color: Color(0x33FFFFFF)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      hintStyle: TextStyle(color: c.mut),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: c.line, width: 2)),
      focusedBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: c.ink, width: 2)),
      errorBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: c.red, width: 2)),
      focusedErrorBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: c.red, width: 2)),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: c.ink,
      thumbColor: c.ink,
      inactiveTrackColor: c.line,
      overlayColor: c.ink.withValues(alpha: .1),
      rangeThumbShape: const RoundRangeSliderThumbShape(),
    ),
  );
}

/// Un colore pieno con il colore del testo che ci sta sopra.
class PackColor {
  final Color color, on;

  const PackColor(this.color, [this.on = benitoDark]);
}

/// Colore di ogni pacchetto: assegnato la prima volta che si vede e poi ricordato,
/// così non cambia quando si aggiungono, spostano o eliminano altri pacchetti.
abstract final class PackColors {
  static const palette = [
    PackColor(Color(0xFFFF6044)),
    PackColor(Color(0xFFFFC833)),
    PackColor(Color(0xFF3D5CF5), Colors.white),
    PackColor(Color(0xFFFF9ED3)),
    PackColor(Color(0xFF8DD2FF)),
    PackColor(Color(0xFF5FD38D)),
    PackColor(Color(0xFFD8C8FF)),
  ];
  static const _key = 'benito_pack_colors';
  static final Map<String, int> _index = {};

  static Future<void> load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return;
      (jsonDecode(raw) as Map).forEach((k, v) => _index['$k'] = v as int);
    } catch (e) {
      debugPrint('BenitoSticker: colori dei pacchetti non letti ($e)');
    }
  }

  static PackColor of(StickerPack pack) {
    final known = _index[pack.id];
    if (known != null) return palette[known % palette.length];
    // Il meno usato tra i pacchetti presenti; a parità, il primo della tavolozza
    final used = List.filled(palette.length, 0);
    for (final p in packs) {
      final i = _index[p.id];
      if (i != null) used[i % palette.length]++;
    }
    var best = 0;
    for (var i = 1; i < used.length; i++) {
      if (used[i] < used[best]) best = i;
    }
    _index[pack.id] = best;
    _save();
    return palette[best];
  }

  static Future<void> _save() async {
    final ids = {for (final p in packs) p.id};
    final data = {
      for (final e in _index.entries)
        if (ids.contains(e.key)) e.key: e.value
    };
    try {
      await (await SharedPreferences.getInstance()).setString(_key, jsonEncode(data));
    } catch (_) {}
  }
}

/// Sa quali pacchetti sono già in WhatsApp (lo chiede a WhatsApp stesso).
class WaStatus extends ChangeNotifier {
  WaStatus._();

  static final instance = WaStatus._();
  static const _channel = MethodChannel('it.andrelp99.benito/main');
  final Map<String, bool> _added = {};

  bool isAdded(StickerPack pack) => _added[pack.id] ?? false;

  Future<void> refresh(Iterable<StickerPack> which) async {
    var changed = false;
    for (final p in which.toList()) {
      try {
        final v = await _channel.invokeMethod<bool>('waIsAdded', {'identifier': p.id}) ?? false;
        if (_added[p.id] != v) {
          _added[p.id] = v;
          changed = true;
        }
      } catch (_) {
        // WhatsApp non installato o non risponde: resta "non in WhatsApp"
      }
    }
    if (changed) notifyListeners();
  }
}
