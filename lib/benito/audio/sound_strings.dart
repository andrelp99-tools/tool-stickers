// BenitoSticker: testi degli sticker con audio.
import 'package:stickers/src/globals.dart';

class SStr {
  static String _t(String it, String en) =>
      const ['en', 'de', 'fr', 'ru'].contains(settingsController.locale) ? en : it;

  static String get title => _t('Audio dello sticker', 'Sticker sound');
  static String get hasSound => _t('Con audio', 'Has sound');
  static String get fromVideo => _t('Da un video', 'From a video');
  static String get fromFile => _t('Da un file', 'From a file');
  static String get fromMic => _t('Microfono', 'Microphone');
  static String get fromYouTube => 'YouTube';
  static String get none => _t('Togli audio', 'Remove sound');
  static String get empty => _t(
      'Scegli da dove prendere il suono. Su WhatsApp lo sticker arriva muto e suona quando lo tocchi.',
      'Pick a sound source. On WhatsApp the sticker arrives muted and plays when tapped.');
  static String get reading => _t('Leggo l\'audio…', 'Reading the sound…');
  static String start(String t) => _t('Inizio $t', 'Start $t');
  static String length(String t) => _t('Durata $t (massimo 10 s)', 'Length $t (10 s max)');
  static String get earlier => _t('Indietro di un decimo', 'Back a tenth');
  static String get later => _t('Avanti di un decimo', 'Forward a tenth');
  static String get listen => _t('Ascolta', 'Listen');
  static String get stop => _t('Ferma', 'Stop');
  static String get save => _t('Usa questo audio', 'Use this sound');
  static String recording(int s) => _t('Registro… $s s', 'Recording… $s s');
  static String get stopRecording => _t('Ferma e usa', 'Stop and use');
  static String get noAudio => _t('Questo file non ha audio', 'This file has no sound');
  static String get failed => _t('Audio non riuscito', 'Sound failed');
  static String get micDenied => _t(
      'Permesso microfono negato. Si cambia in Impostazioni, App, BenitoSticker, Autorizzazioni.',
      'Microphone permission denied. Change it in Settings, Apps, BenitoSticker, Permissions.');
  static String get oldAndroid => _t('Serve Android 10 o successivo', 'Android 10 or later is needed');
  static String get waTooOld => _t(
      'Pacchetto aggiunto, ma senza audio: aggiorna WhatsApp (serve la 2.26.48.10)',
      'Pack added, but without sound: update WhatsApp (2.26.48.10 needed)');

  // YouTube
  static String get ytTitle => _t('Audio da YouTube', 'Sound from YouTube');
  static String get ytSteps => _t(
      '1. In YouTube ReVanced tocca Condividi e scegli YTDLnis.\n'
          '2. In YTDLnis scegli Audio. Se tagli lì, scarichi solo il pezzo che vuoi.\n'
          '3. A fine scaricamento condividi il file con BenitoSticker, oppure torna qui e usa "Da un file".',
      '1. In YouTube ReVanced tap Share and choose YTDLnis.\n'
          '2. In YTDLnis choose Audio. Cut it there to download only the part you want.\n'
          '3. When done, share the file with BenitoSticker, or come back and use "From a file".');
  static String get ytWhy => _t(
      'BenitoSticker non scarica da YouTube: YouTube passa alle altre app solo il link. '
          'Le regole di YouTube vietano di scaricare i video senza permesso.',
      'BenitoSticker does not download from YouTube: YouTube only gives other apps the link. '
          'YouTube rules forbid downloading videos without permission.');
  static String get ytOpen => _t('Apri YTDLnis', 'Open YTDLnis');
  static String get ytMissing => _t('YTDLnis non è installata', 'YTDLnis is not installed');
  static String get ytGet => _t('Scaricala', 'Get it');

  // Audio condiviso
  static String get chooseSticker => _t('Su quale sticker?', 'Which sticker?');
  static String get noStickers => _t('Prima crea uno sticker, poi condividi di nuovo l\'audio.',
      'Create a sticker first, then share the sound again.');
}
