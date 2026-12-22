# BenitoSticker

Fork personale di [Stickers](https://github.com/lolocomotive/stickers) (lolocomotive, GPL-3.0).

## Modifiche rispetto all'originale
- Nome app **BenitoSticker**, applicationId `it.andrelp99.benitosticker` (namespace Kotlin invariato per facilitare il sync).
- Traduzione italiana (`lib/l10n/app_it.arb`), italiano predefinito.
- Firma opzionale in `android/app/build.gradle` (senza `key.properties` → firma debug).
- Build e release automatiche con GitHub Actions (`.github/workflows/build.yml`), aggiornamenti via Obtainium.

- **Aspetto nuovo** (`lib/benito/ui/`, mockup approvato il 22/12/2026), tre schermate senza sottomenu:
  - **Casa** (`home_page.dart`): una fascia colorata per pacchetto, ricerca e filtro. "Aggiungi sticker" (`add_sheet.dart`)
    raccoglie tutte le fonti: foto, video, ricevuti su WhatsApp, chat di TikTok, file di un pacchetto, pacchetto vuoto.
  - **Pacchetto** (`pack_page.dart`): griglia, otto azioni sempre in vista, scelta di più sticker. Al posto delle conferme c'è
    "Annulla" (`undo.dart`: copia i file in `cache/benito_undo`, vale l'ultima operazione, si svuota all'avvio).
  - **Sticker** (`editor_page.dart`): ritaglio, rotazione, sfondo, durata, testo, disegno, emoji e suono insieme, anche per gli
    sticker già salvati e per le icone. `editor_model.dart` disegna sia l'anteprima sia il file, sempre in 512x512.
    `editor_media.dart` apre i file e li codifica. Ritaglio e rotazione dei video: angoli `quad` e zona `clip` passati a `OverlayGL.kt`.
  - `theme.dart`: colori, tema chiaro e scuro. Il colore di un pacchetto si assegna una volta e resta (SharedPreferences
    `benito_pack_colors`), i dati dei pacchetti non cambiano. Caratteri Gabarito e Onest (OFL), icone Tabler (MIT) in `assets/benito/`.
  - Limite: di uno sticker salvato resta solo l'immagine finale, quindi le scritte vecchie non si riscrivono.
  - Vecchie schermate non più usate, da togliere solo con l'ok di Andrea: in `lib/src/pages/` `sticker_packs_page`, `sticker_pack_page`,
    `select_pack_page`, `crop_page`, `edit_page`, `video_crop_page`; dialoghi e widget collegati; `showBenitoImportSheet`,
    `remove_bg.dart`, i pulsanti di `pack_tools.dart`.
- **Da WhatsApp** (`lib/benito/raccolta/`): ordina gli sticker passati nelle chat. Filtri: da ordinare, salvati, doppioni,
  animati, scartati, già nei pacchetti. Azioni: metti in un pacchetto, scarta, copia per il PC; tutte annullabili tranne la copia.
  - Cartelle in sola lettura, una autorizzazione ciascuna: `Media/WhatsApp Stickers` (tutti i file, prima solo i 300 più recenti)
    e, facoltativa, `Backups/Stickers`. Da WhatsApp non si cancella niente: scartare vale solo dentro l'app.
  - Copia di ogni sticker in `documenti/raccolta/<sha256>.webp`, stato in `raccolta.json`. Serve perché WhatsApp cancella il
    file insieme alla chat. I "da ordinare" restano; scartati e già ordinati spariti da WhatsApp vengono dimenticati.
  - **Salvati**: i file in `Backups/Stickers` sono cifrati, ma il nome è lo SHA-256 (base64, `-` al posto di `/`) dello sticker.
    Comprende preferiti, recenti e creati insieme. Idea da Sticker Search (krisgarg25, MIT), codice riscritto. **Da provare sul telefono.**
  - **Doppioni**: firma 16x16 del primo fotogramma (`doppioni.dart`), confrontata anche con i pacchetti. Soglie provate su 48 immagini:
    ricompressi differenza massima 5, stessa immagine con altra scritta almeno 27, limite 12. Resta il salvato, poi il file più grande.
  - **Copia per il PC**: zip con una cartella per pacchetto e "Da ordinare", più `benitosticker.json`; il suono sta accanto allo sticker (`01.webp`, `01.opus`). Riaperto da "File di un pacchetto"
    aggiunge solo quello che manca (aggancio in `importPack`, `load_store.dart`).
  - Limite: gli sticker ricevuti con audio arrivano muti, il suono resta nella memoria privata di WhatsApp.
  - Test: `flutter test test/raccolta`.
- **Tastiera sticker**: si attiva da Impostazioni.
- **Prove automatiche**: `flutter test` (canali Android simulati). Codifica vera, video e "Togli sfondo" si provano solo sul telefono.
- **Aggiungi a WhatsApp riscritto** (`lib/benito/whatsapp_send.dart`, `kotlin/.../benito/whatsapp/`): la libreria originale
  (whatsapp_stickers_plus) non funzionava più con WhatsApp recente ("handleStickerPackPreviewResult/failed" anche con
  sticker validi). Ora provider proprio `${applicationId}.benito.stickers` col formato del progetto ufficiale
  WhatsApp/stickers (nov 2025, colonna `sticker_accessibility_text` inclusa) e intent diretto a WhatsApp.
  Prima dell'invio ogni sticker viene controllato e, se serve, ricodificato (512x512, ≤100/500 kB, tipo del pacchetto);
  file pronti in `packs/<id>/wa/`, elenco in `packs/whatsapp.json`. Se WhatsApp rifiuta: pulsante "Copia diagnosi".
- **Copia / taglia / incolla sticker**: pacchetto pieno → il resto va in "Nome 2"; animati e fissi non si mescolano
  ("Nome animati" / "Nome fissi").
- **Sticker con audio** (`lib/benito/audio/`, `kotlin/.../benito/audio/`): da video, file, microfono o audio condiviso da
  un'altra app. Regole nel README ufficiale WhatsApp/stickers: `.opus` (Ogg) mono, max 10 s e 256 kB, colonna
  `sticker_sound_file_name` nel provider, WhatsApp 2.26.48.10 o successivo. Un audio non valido fa rifiutare tutto il
  pacchetto: `isValidSound` fa gli stessi controlli e nel dubbio manda lo sticker muto.
  - Conversione con i codec di Android (serve Android 10), nessuna libreria. Il file Ogg lo scrive `OggOpus.kt`, così la
    durata è esatta. Volume portato verso -18 dB.
  - `Sticker.sound` è il percorso del file. Per copiare sticker tra pacchetti: `copyStickersInto`. Per toglierli: `removeStickers`.
  - WhatsApp Business rifiuta i pacchetti con audio (WhatsApp/stickers#1185): il provider lo riconosce e li dà muti.
  - Sticker ricevuti: WhatsApp salva solo il .webp, l'audio non si recupera (WhatsApp/stickers#1187).
  - YouTube: ReVanced passa alle altre app solo il link. Il pulsante spiega come usare YTDLnis (app a parte, GPL-3.0) e
    BenitoSticker riceve il file audio condiviso. Niente scaricamento da YouTube nell'app (vietato dalle sue regole).
- **Icona**: foto scelta da Andrea (icona adattiva in `mipmap-anydpi-v26`, sfondo nero).
- Codice aggiunto in `lib/benito/`, `android/.../kotlin/it/andrelp99/benito/`, `android/.../cpp/benito_webp.cpp`; nei file originali solo poche righe marcate "BenitoSticker".

## In sospeso
- "Da WhatsApp" da provare sul telefono: filtro "Salvati", tempi con migliaia di sticker, zip aperto sul PC.
- Sticker con audio: prova sul telefono, con almeno 3 sticker e WhatsApp 2.26.48.10 o successivo.
- Aspetto nuovo: prova sul telefono di "Togli sfondo", video con ritaglio e rotazione, gesti con due dita sulle scritte.
- Decidere se togliere le vecchie schermate.
