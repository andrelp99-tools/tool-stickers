// BenitoSticker: apre la schermata "Da WhatsApp" (lib/benito/raccolta), dove si ordinano
// gli sticker della cartella "WhatsApp Stickers".
import 'package:flutter/material.dart';
import 'package:stickers/benito/raccolta/raccolta.dart';
import 'package:stickers/benito/raccolta/raccolta_page.dart';

Future<void> openWhatsAppReceivedImport(BuildContext context, {bool forcePick = false}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => RaccoltaPage(raccolta: Raccolta.instance, forcePick: forcePick),
    ));
