// BenitoSticker: testi delle funzioni aggiunte (italiano + inglese), separati
// dai file .arb originali per non creare conflitti negli aggiornamenti del fork.
import 'package:stickers/src/globals.dart';

class BStr {
  static bool get _it => settingsController.locale != 'en' &&
      settingsController.locale != 'de' &&
      settingsController.locale != 'fr' &&
      settingsController.locale != 'ru';

  static String _t(String it, String en) => _it ? it : en;

  // Menu importa
  static String get importFrom => _t('Importa', 'Import');
  static String get importFile => _t('Da file (.zip, .wastickers…)', 'From file (.zip, .wastickers…)');
  static String get importTikTok => _t('Da TikTok (sticker in chat)', 'From TikTok (chat stickers)');
  static String get importTikTokDesc =>
      _t('Accedi a TikTok, apri una chat e scorri: gli sticker vengono raccolti da soli',
          'Log in to TikTok, open a chat and scroll: stickers are collected automatically');

  static String get importWhatsApp => _t('Sticker ricevuti su WhatsApp', 'Stickers received on WhatsApp');
  static String get importWhatsAppDesc => _t(
      'Mettili nei tuoi pacchetti, così li usi anche su Instagram e TikTok',
      'Put them in your packs, so you can use them on Instagram and TikTok too');
  static String get waFolderHelp => _t(
      'Si apre la cartella "WhatsApp Stickers": tocca "Usa questa cartella" e poi "Consenti". '
          'Va fatto solo la prima volta.',
      'The "WhatsApp Stickers" folder opens: tap "Use this folder", then "Allow". Only needed the first time.');
  static String get waFolderNotFound => _t(
      'Se la cartella non si apre da sola: Android → media → com.whatsapp → WhatsApp → Media → WhatsApp Stickers.',
      'If the folder does not open automatically: Android → media → com.whatsapp → WhatsApp → Media → WhatsApp Stickers.');
  static String get changeFolder => _t('Cambia cartella', 'Change folder');
  static String get packTitleWhatsApp => _t('Ricevuti WhatsApp', 'WhatsApp received');
  static String get packTitleWhatsAppAnimated => _t('Ricevuti WhatsApp animati', 'WhatsApp received animated');
  static String get cont => _t('Continua', 'Continue');
  static String get cancel => _t('Annulla', 'Cancel');

  // Tastiera
  static String get keyboard => _t('Tastiera sticker', 'Sticker keyboard');
  static String get keyboardOff => _t(
      'Non attiva: tocca per attivarla (Impostazioni → BenitoSticker)',
      'Not enabled: tap to enable it (Settings → BenitoSticker)');
  static String get keyboardOn => _t(
      'Attiva. In una chat tieni premuto il tasto tastiera/globo di Gboard per sceglierla',
      'Enabled. In a chat, long-press the keyboard/globe key in Gboard to pick it');

  // Rimuovi sfondo
  static String get removeBg => _t('Rimuovi sfondo', 'Remove background');
  static String get removeBgFailed => _t(
      'Sfondo non rimosso. Se è il primo utilizzo, il modello si sta scaricando: riprova tra poco.',
      'Background not removed. If this is the first use, the model is downloading: try again shortly.');

  // Pagina TikTok
  static String get tiktokTitle => _t('Sticker da TikTok', 'TikTok stickers');
  static String found(int n) => _t('$n trovati', '$n found');
  static String get next => _t('Avanti', 'Next');
  static String get tiktokHelp => _t(
      'Accedi con email e password, vai su Messaggi e apri una chat. Scorri la chat: '
          'ogni sticker visibile viene raccolto. Poi tocca Avanti.',
      'Log in with email and password, go to Messages and open a chat. Scroll the chat: '
          'every visible sticker is collected. Then tap Next.');
  static String get gotIt => _t('Ho capito', 'Got it');
  static String get allImages => _t('Prendi tutte le immagini della chat', 'Grab all chat images');
  static String get allImagesDesc => _t(
      'Se gli sticker non vengono trovati, raccoglie tutte le immagini visibili. Poi scegli tu quali tenere.',
      'If stickers are not detected, collects every visible image. You choose which ones to keep.');
  static String get reload => _t('Ricarica', 'Reload');
  static String get help => _t('Aiuto', 'Help');

  // Selezione
  static String get chooseStickers => _t('Scegli gli sticker', 'Choose stickers');
  static String get downloading => _t('Scarico gli sticker…', 'Downloading stickers…');
  static String get converting => _t('Converto per WhatsApp…', 'Converting for WhatsApp…');
  static String importN(int n) => _t('Importa ($n)', 'Import ($n)');
  static String get selectAll => _t('Seleziona tutti', 'Select all');
  static String get selectNone => _t('Deseleziona tutti', 'Select none');
  static String get alreadyImported => _t('già importato', 'already imported');
  static String get nothingDownloaded =>
      _t('Nessuno sticker scaricato. Riprova o usa "Prendi tutte le immagini".',
          'No stickers downloaded. Try again or use "Grab all images".');
  static String failedN(int n) => _t('$n non riusciti', '$n failed');
  static String get importDone => _t('Importazione completata', 'Import complete');
  static String importSummary(int n, List<String> packs) => _t(
      '$n sticker aggiunti a: ${packs.join(', ')}.\n\nApri il pacchetto e tocca "Aggiungi a WhatsApp".',
      '$n stickers added to: ${packs.join(', ')}.\n\nOpen the pack and tap "Add to WhatsApp".');
  static String get tooFewWarning => _t(
      'Nota: WhatsApp accetta pacchetti con almeno 3 sticker.',
      'Note: WhatsApp only accepts packs with at least 3 stickers.');
  static String get packTitleTikTok => 'TikTok';
  static String get packTitleTikTokAnimated => _t('TikTok animati', 'TikTok animated');
  static String get ok => 'OK';

  // Aggiungi a WhatsApp
  static String get waPreparing => _t('Preparo il pacchetto per WhatsApp…', 'Preparing the pack for WhatsApp…');
  static String get waAdded => _t('Pacchetto aggiunto a WhatsApp', 'Pack added to WhatsApp');
  static String get waAlready => _t('Il pacchetto è già in WhatsApp', 'The pack is already in WhatsApp');
  static String get waFailed => _t('WhatsApp non ha accettato il pacchetto', 'WhatsApp did not accept the pack');
  static String get waNotInstalled => _t('WhatsApp non è installato', 'WhatsApp is not installed');
  static String get waTooFew => _t('Servono almeno 3 sticker', 'At least 3 stickers are needed');
  static String waRepaired(int n) => _t('$n sticker sistemati per WhatsApp', '$n stickers fixed for WhatsApp');
  static String get copyDiagnosis => _t('Copia diagnosi', 'Copy diagnosis');
  static String get diagnosisCopied => _t(
      'Diagnosi copiata: incollala nella chat con Claude', 'Diagnosis copied: paste it in the chat with Claude');
  static String get close => _t('Chiudi', 'Close');

  // Copia / sposta
  static String selectedN(int n) => _t('$n selezionati', '$n selected');
  static String get copy => _t('Copia', 'Copy');
  static String get cut => _t('Taglia', 'Cut');
  static String get copyTo => _t('Copia in…', 'Copy to…');
  static String get moveTo => _t('Sposta in…', 'Move to…');
  static String get deleteSelected => _t('Elimina selezionati', 'Delete selected');
  static String deleteNConfirm(int n) => _t('Eliminare $n sticker?', 'Delete $n stickers?');
  static String pasteN(int n) => _t('Incolla ($n)', 'Paste ($n)');
  static String copiedN(int n) => _t('$n sticker copiati: apri un pacchetto e tocca Incolla',
      '$n stickers copied: open a pack and tap Paste');
  static String cutN(int n) => _t('$n sticker tagliati: apri un pacchetto e tocca Incolla',
      '$n stickers cut: open a pack and tap Paste');
  static String get clearClipboard => _t('Svuota appunti', 'Clear clipboard');
  static String pastedSummary(int n, List<String> packs) =>
      _t('$n sticker in: ${packs.join(', ')}', '$n stickers in: ${packs.join(', ')}');
  static String get chooseTargetPack => _t('Scegli il pacchetto', 'Choose the pack');
  static String get newPack => _t('Nuovo pacchetto', 'New pack');
  static String get packName => _t('Nome del pacchetto', 'Pack name');
  static String get create => _t('Crea', 'Create');
  static String get packMenu => _t('Altro', 'More');
  static String get copyAllStickers => _t('Copia tutti gli sticker', 'Copy all stickers');
  static String get copyPackInto => _t('Copia tutto in un altro pacchetto…', 'Copy all into another pack…');
  static String get movePackInto => _t('Sposta tutto in un altro pacchetto…', 'Move all into another pack…');
  static String get duplicatePack => _t('Duplica pacchetto', 'Duplicate pack');
  static String get copySuffix => _t('copia', 'copy');
  static String get animatedSuffix => _t('animati', 'animated');
  static String get staticSuffix => _t('fissi', 'static');
  static String get cantPasteSame => _t('Sono già in questo pacchetto', 'They are already in this pack');
  static String get full => _t('pieno', 'full');

  // Nuovo aspetto: casa, pacchetto, sticker (lib/benito/ui)
  static String get addStickers => _t('Aggiungi sticker', 'Add stickers');
  static String get settings => _t('Impostazioni', 'Settings');
  static String get findPack => _t('Cerca e filtra', 'Search and filter');
  static String get packNameHint => _t('Nome del pacchetto', 'Pack name');
  static String get all => _t('Tutti', 'All');
  static String get none => _t('Nessuno', 'None');
  static String get statics => _t('Fissi', 'Static');
  static String get animateds => _t('Animati', 'Animated');
  static String get noPackFound => _t('Nessun pacchetto con questo nome.', 'No pack with this name.');
  static String get homeEmpty => _t('Qui vedrai i tuoi pacchetti.', 'Your packs will show up here.');
  static String get homeEmptyDesc => _t(
      'Tocca "Aggiungi sticker": puoi partire da una foto, da un video o dagli sticker ricevuti.',
      'Tap "Add stickers": start from a photo, a video or the stickers you received.');
  static String get emptyPack => _t('Vuoto, pronto da riempire', 'Empty, ready to fill');
  static String get inWhatsApp => _t('in WhatsApp', 'in WhatsApp');
  static String get inWhatsAppCap => _t('In WhatsApp', 'In WhatsApp');
  static String get notInWhatsApp => _t('Non in WhatsApp', 'Not in WhatsApp');
  static String get srcPhoto => _t('Foto', 'Photo');
  static String get srcPhotoDesc => _t('Ritaglia, togli lo sfondo, scrivi', 'Crop, remove background, write');
  static String get srcVideo => _t('Video', 'Video');
  static String get srcVideoDesc => _t('Diventa uno sticker animato', 'Becomes an animated sticker');
  static String get srcWa => _t('Ricevuti su WhatsApp', 'Received on WhatsApp');
  static String get srcWaDesc => _t('Prendi quelli che ti hanno mandato', 'Take the ones people sent you');
  static String get srcTikTok => _t('Chat di TikTok', 'TikTok chats');
  static String get srcTikTokDesc =>
      _t('Apri la chat e scorri, li raccoglie da solo', 'Open the chat and scroll, it collects them');
  static String get srcFile => _t('File di un pacchetto', 'Pack file');
  static String get srcEmpty => _t('Pacchetto vuoto', 'Empty pack');
  static String get srcEmptyDesc => _t('Scegli nome e tipo, lo riempi dopo', 'Pick name and type, fill it later');
  static String get back => _t('Indietro', 'Back');
  static String get packFull => _t('Pacchetto pieno: 30 sticker sono il massimo di WhatsApp',
      'Pack full: 30 stickers is WhatsApp\'s limit');
  static String get select => _t('Seleziona', 'Select');
  static String chosenN(int n) => _t('$n scelti', '$n chosen');
  static String countOf30(int n, bool animated) =>
      _t('$n di 30${animated ? ', animati' : ''}', '$n of 30${animated ? ', animated' : ''}');
  static String stickerN(int n) => _t('Sticker $n', 'Sticker $n');
  static String get wholePack => _t('Tutto il pacchetto', 'Whole pack');
  static String get nameAndIcon => _t('Nome e icona', 'Name and icon');
  static String get share => _t('Condividi', 'Share');
  static String get copyAll => _t('Copia tutti', 'Copy all');
  static String get paste => _t('Incolla', 'Paste');
  static String get duplicate => _t('Duplica', 'Duplicate');
  static String get delete => _t('Elimina', 'Delete');
  static String get addToWa => _t('Aggiungi a WhatsApp', 'Add to WhatsApp');
  static String get updateWa => _t('Aggiorna in WhatsApp', 'Update in WhatsApp');
  static String missingForWa(int n) => n == 1
      ? _t('Manca 1 sticker per WhatsApp', '1 more sticker for WhatsApp')
      : _t('Mancano $n sticker per WhatsApp', '$n more stickers for WhatsApp');
  static String get undo => _t('Annulla', 'Undo');
  static String get undone => _t('Annullato', 'Undone');
  static String nStickers(int n) => _t('$n sticker', n == 1 ? '1 sticker' : '$n stickers');
  static String movedSummary(int n, List<String> packs) =>
      _t('$n sticker spostati in ${packs.join(', ')}', '${nStickers(n)} moved to ${packs.join(', ')}');
  static String deletedN(int n) => _t(n == 1 ? 'Sticker eliminato' : '$n sticker eliminati', '${nStickers(n)} deleted');
  static String packDeleted(String t) => _t('$t eliminato', '$t deleted');
  static String get duplicated => _t('Pacchetto duplicato', 'Pack duplicated');
  static String get copyToTitle => _t('Copia in', 'Copy to');
  static String get moveToTitle => _t('Sposta in', 'Move to');
  static String get addToTitle => _t('Aggiungi a', 'Add to');
  static String get saveIn => _t('Salva in', 'Save in');
  static String get name => _t('Nome', 'Name');
  static String get author => _t('Autore', 'Author');
  static String get icon => _t('Icona', 'Icon');
  static String get iconFromPhoto => _t('Icona da una foto', 'Icon from a photo');
  static String get moreFields => _t('Siti e licenza', 'Websites and licence');
  static String get type => _t('Tipo', 'Type');
  static String get save => _t('Salva', 'Save');
  static String get newSticker => _t('Nuovo sticker', 'New sticker');
  static String get sticker => _t('Sticker', 'Sticker');
  static String get packIcon => _t('Icona del pacchetto', 'Pack icon');
  static String get crop => _t('Ritaglia', 'Crop');
  static String get rotate => _t('Ruota', 'Rotate');
  static String get duration => _t('Durata', 'Duration');
  static String get cutout => _t('Togli sfondo', 'Remove background');
  static String get text => _t('Testo', 'Text');
  static String get draw => _t('Disegna', 'Draw');
  static String get sound => _t('Suono', 'Sound');
  static String get emoji => _t('Emoji', 'Emoji');
  static String get undoEdit => _t('Annulla modifica', 'Undo change');
  static String get redoEdit => _t('Ripeti modifica', 'Redo change');
  static String get cropWhole => _t('Intero', 'Whole');
  static String get cropFree => _t('Libero', 'Free');
  static String get cropHint => _t('Trascina gli angoli per tagliare, il centro per spostare.',
      'Drag the corners to crop, the middle to move.');
  static String get trimHint => _t('Al massimo 10 secondi, è il limite di WhatsApp.', 'Up to 10 seconds, WhatsApp\'s limit.');
  static String get start => _t('Inizio', 'Start');
  static String get end => _t('Fine', 'End');
  static String get writeHere => _t('Scrivi qui', 'Write here');
  static String get addText => _t('Altra scritta', 'Another text');
  static String get removeText => _t('Togli scritta', 'Remove text');
  static String get color => _t('Colore', 'Colour');
  static String get pickFromImage => _t('Prendi un colore dallo sticker', 'Pick a colour from the sticker');
  static String get size => _t('Grandezza', 'Size');
  static String get outline => _t('Contorno', 'Outline');
  static String get outlineColor => _t('Colore del contorno', 'Outline colour');
  static String get moreFonts => _t('Altri font', 'More fonts');
  static String get textHint => _t('Trascina la scritta per spostarla. Con due dita la ingrandisci e la giri.',
      'Drag the text to move it. Use two fingers to resize and turn it.');
  static String get thickness => _t('Spessore', 'Thickness');
  static String get drawHint => _t('Disegna con il dito sullo sticker.', 'Draw on the sticker with your finger.');
  static String get emojiLabel => _t('Emoji collegate, da 1 a 3', 'Linked emojis, 1 to 3');
  static String get emojiHint => _t('WhatsApp le usa per trovare lo sticker.', 'WhatsApp uses them to find the sticker.');
  static String savedIn(String p) => _t('Sticker salvato in $p', 'Sticker saved in $p');
  static String get saving => _t('Preparo lo sticker…', 'Preparing the sticker…');
  static String get tooBig => _t(
      'Sticker troppo pesante per WhatsApp. Accorcia la durata e riprova.',
      'Sticker too heavy for WhatsApp. Shorten it and try again.');
  static String get saveFailed => _t('Sticker non salvato', 'Sticker not saved');
  static String get loadFailed => _t('File non leggibile', 'File not readable');
  static String addNTo(int n) => _t('Aggiungi $n a…', 'Add $n to…');
  static String autoPack(String t) => _t('$t, in automatico', '$t, automatic');
  static String get autoPackDesc => _t('Divide da solo fissi e animati', 'Splits static and animated by itself');
}
