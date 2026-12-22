// BenitoSticker: testi della schermata "Da WhatsApp" (italiano + inglese).
import 'package:stickers/src/globals.dart';

class RStr {
  static bool get _it => !const ['en', 'de', 'fr', 'ru'].contains(settingsController.locale);

  static String _t(String it, String en) => _it ? it : en;

  static String get title => _t('Da WhatsApp', 'From WhatsApp');
  static String get todo => _t('Da ordinare', 'To sort');
  static String get saved => _t('Salvati', 'Saved');
  static String get duplicates => _t('Doppioni', 'Duplicates');
  static String get animated => _t('Animati', 'Animated');
  static String get discarded => _t('Scartati', 'Discarded');
  static String get packed => _t('Già nei pacchetti', 'Already in packs');

  static String get todoEmpty => _t('Tutto ordinato.', 'All sorted.');
  static String get savedEmpty => _t('Nessuno sticker salvato da ordinare.', 'No saved stickers to sort.');
  static String get duplicatesEmpty => _t('Nessun doppione.', 'No duplicates.');
  static String get duplicatesSearching => _t('Cerco i doppioni…', 'Looking for duplicates…');
  static String get animatedEmpty => _t('Nessuno sticker animato da ordinare.', 'No animated stickers to sort.');
  static String get discardedEmpty => _t('Nessuno sticker scartato.', 'No discarded stickers.');
  static String get packedEmpty =>
      _t('Qui trovi gli sticker già messi nei pacchetti.', 'Stickers you already put in packs show up here.');

  static String get savedHint => _t(
      'Preferiti, recenti e creati in WhatsApp, insieme.', 'Favourites, recent ones and ones made in WhatsApp, together.');
  static String get duplicatesHint => _t('Uguali a uno sticker che resta o che è già in un pacchetto.',
      'Same as a sticker that stays, or one already in a pack.');
  static String get discardedHint =>
      _t('Restano qui e in WhatsApp, puoi recuperarli.', 'They stay here and in WhatsApp, you can bring them back.');

  static String get savedAsk => _t(
      'Per riconoscere gli sticker salvati in WhatsApp serve un\'altra cartella. '
          'Si apre "Stickers": tocca "Usa questa cartella" e poi "Consenti".',
      'Finding the stickers saved in WhatsApp needs one more folder. '
          '"Stickers" opens: tap "Use this folder", then "Allow".');
  static String get savedPath => _t(
      'Se non si apre da sola: Android, media, com.whatsapp, WhatsApp, Backups, Stickers.',
      'If it does not open by itself: Android, media, com.whatsapp, WhatsApp, Backups, Stickers.');
  static String get folderAsk => _t(
      'Si apre la cartella "WhatsApp Stickers": tocca "Usa questa cartella" e poi "Consenti". Serve solo la prima volta.',
      'The "WhatsApp Stickers" folder opens: tap "Use this folder", then "Allow". Only needed the first time.');
  static String get folderPath => _t(
      'Se non si apre da sola: Android, media, com.whatsapp, WhatsApp, Media, WhatsApp Stickers.',
      'If it does not open by itself: Android, media, com.whatsapp, WhatsApp, Media, WhatsApp Stickers.');
  static String get chooseFolder => _t('Scegli la cartella', 'Choose the folder');

  static String copying(int done, int total) =>
      total == 0 ? _t('Leggo la cartella…', 'Reading the folder…') : _t('Copio $done di $total', 'Copying $done of $total');
  static String unread(int n) => _t(n == 1 ? '1 sticker non leggibile' : '$n sticker non leggibili',
      n == 1 ? '1 sticker could not be read' : '$n stickers could not be read');
  static String get readFailed => _t('Cartella di WhatsApp non leggibile', 'WhatsApp folder not readable');
  static String get tryAgain => _t('Riprova', 'Try again');

  static String get putInPack => _t('Metti in un pacchetto', 'Put in a pack');
  static String get putIn => _t('Metti in', 'Put in');
  static String get orNewPack => _t('Oppure un pacchetto nuovo', 'Or a new pack');
  static String get discard => _t('Scarta', 'Discard');
  static String get recover => _t('Recupera', 'Bring back');
  static String discardDuplicates(int n) =>
      _t(n == 1 ? 'Scarta il doppione' : 'Scarta $n doppioni', n == 1 ? 'Discard the duplicate' : 'Discard $n duplicates');
  static String discardedN(int n) =>
      _t(n == 1 ? '1 sticker scartato' : '$n sticker scartati', n == 1 ? '1 sticker discarded' : '$n stickers discarded');
  static String recoveredN(int n) => _t(n == 1 ? '1 sticker recuperato' : '$n sticker recuperati',
      n == 1 ? '1 sticker brought back' : '$n stickers brought back');
  static String putDone(int n, List<String> packs) => _t('$n sticker in ${packs.join(', ')}',
      '$n ${n == 1 ? 'sticker' : 'stickers'} in ${packs.join(', ')}');
  static String notConverted(int n) => _t(n == 1 ? '1 non riuscito' : '$n non riusciti', '$n failed');
  static String get preparing => _t('Preparo gli sticker…', 'Preparing the stickers…');

  static String get pcCopy => _t('Salva una copia per il PC', 'Save a copy for the PC');
  static String get pcTitle => _t('Copia per il PC', 'Copy for the PC');
  static String get pcDesc => _t(
      'Un file zip con una cartella per pacchetto, più gli sticker da ordinare. Sul PC si apre con Esplora file. '
          'BenitoSticker lo può riaprire, per esempio su un telefono nuovo.',
      'A zip file with one folder per pack, plus the stickers to sort. It opens in any file manager on the PC. '
          'BenitoSticker can open it again, for example on a new phone.');
  static String get pcShare => _t('Condividi lo zip', 'Share the zip');
  static String get pcFailed => _t('Copia non riuscita, controlla lo spazio libero', 'Copy failed, check the free space');
  static String get animatedTag => _t('animato', 'animated');
}
