# BenitoSticker

Fork personale di [Stickers](https://github.com/lolocomotive/stickers) (lolocomotive, GPL-3.0).

## Modifiche rispetto all'originale
- Nome app **BenitoSticker**, applicationId `it.andrelp99.benitosticker` (namespace Kotlin invariato per facilitare il sync).
- Traduzione italiana (`lib/l10n/app_it.arb`), italiano predefinito.
- Firma opzionale in `android/app/build.gradle` (senza `key.properties` → firma debug).
- Build e release automatiche con GitHub Actions (`.github/workflows/build.yml`), aggiornamenti via Obtainium.

- Menu **Importa** (icona in alto nella home):
  - **Da TikTok**: TikTok web (versione desktop) dentro l'app, raccolta automatica degli sticker delle chat, scelta, conversione e pacchetti "TikTok" / "TikTok animati".
  - **Sticker ricevuti su WhatsApp**: apre la schermata "Da WhatsApp" (vedi sotto).
  - **Tastiera sticker**: attivazione della tastiera Android con i pacchetti dell'app (+ recenti).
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
  - **Copia per il PC**: zip con una cartella per pacchetto e "Da ordinare", più `benitosticker.json`. Riaperto da "File di un pacchetto"
    aggiunge solo quello che manca (aggancio in `importPack`, `load_store.dart`).
  - Limite: gli sticker ricevuti con audio arrivano muti, il suono resta nella memoria privata di WhatsApp.
  - Test: `flutter test test/raccolta`.
- **Rimuovi sfondo** (ML Kit, sul telefono) nella schermata di ritaglio.
- **Aggiungi a WhatsApp riscritto** (`lib/benito/whatsapp_send.dart`, `kotlin/.../benito/whatsapp/`): la libreria originale
  (whatsapp_stickers_plus) non funzionava più con WhatsApp recente ("handleStickerPackPreviewResult/failed" anche con
  sticker validi). Ora provider proprio `${applicationId}.benito.stickers` col formato del progetto ufficiale
  WhatsApp/stickers (nov 2025, colonna `sticker_accessibility_text` inclusa) e intent diretto a WhatsApp.
  Prima dell'invio ogni sticker viene controllato e, se serve, ricodificato (512x512, ≤100/500 kB, tipo del pacchetto);
  file pronti in `packs/<id>/wa/`, elenco in `packs/whatsapp.json`. Se WhatsApp rifiuta: pulsante "Copia diagnosi".
- **Copia / taglia / incolla sticker** (tieni premuto per selezionare): Copia, Taglia, Copia in…, Sposta in…, Elimina;
  pulsante Incolla nei pacchetti. Menu ⋮ del pacchetto: copia tutti, copia/sposta tutto in un altro, duplica.
  Pacchetto pieno → il resto va in "Nome 2"; animati e fissi non si mescolano ("Nome animati" / "Nome fissi").
- **Icona**: foto scelta da Andrea (icona adattiva in `mipmap-anydpi-v26`, sfondo nero).
- Codice aggiunto in `lib/benito/`, `android/.../kotlin/it/andrelp99/benito/`, `android/.../cpp/benito_webp.cpp`; nei file originali solo poche righe marcate "BenitoSticker".

## In sospeso
- "Da WhatsApp" da provare sul telefono: filtro "Salvati", tempi con migliaia di sticker, zip aperto sul PC.
