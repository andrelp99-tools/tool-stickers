import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:stickers/src/data/sticker_pack.dart';
import 'package:stickers/src/settings/settings_controller.dart';

late List<StickerPack> packs;
final navigatorKey = GlobalKey<NavigatorState>();
late SettingsController settingsController;

/// BenitoSticker: la schermata iniziale, qualunque sia, quando va ridisegnata.
abstract interface class HomeUpdater {
  void update();
}

HomeUpdater? homeState;
PackageInfo? info;

final List<Color> colors = [
  Colors.pink,
  Colors.red,
  Colors.deepOrange,
  Colors.amber,
  Colors.yellow,
  Colors.lime,
  Colors.lightGreen,
  Colors.blueGrey,
  Colors.white,
  Colors.purple,
  Colors.deepPurple,
  Colors.indigo,
  Colors.blue,
  Colors.cyan,
  Colors.teal,
  Colors.green,
  Colors.brown,
  Colors.black,
  Colors.transparent,
];
