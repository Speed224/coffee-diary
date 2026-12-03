# Pubblicare Coffee Diary su Google Play — guida passo passo

Guida per il proprietario (account sviluppatore personale, **non commerciante** ai sensi del DSA UE; app
gratuita, senza pubblicità e senza acquisti in-app). Le risposte sono verificate sul codice di
`1.0.0-rc.14` (2026-12-03); prima di ogni invio ricontrolla la sezione [Sicurezza dei dati](#6-sicurezza-dei-dati)
se nel frattempo sono cambiati permessi, dipendenze o funzioni online.

I nomi delle voci della Console possono cambiare leggermente: qui sono in italiano con l'inglese tra
parentesi.

## 0. Prima di iniziare (una volta)

1. **Pagina privacy online aggiornata.** L'URL delle norme sulla privacy è
   `https://speed224.dev/coffee-diary/privacy/`, aggiornata il **2026-12-03** (include "Sincronizza online" e
   il contatto `info@speed224.dev`): vedi la [sezione 13](#13-pagina-privacy-differenze-da-correggere).
2. **Google Cloud, schermata di consenso OAuth** (progetto usato per Google Drive): stato di pubblicazione
   **In produzione** ("In production"). In stato "Test" solo gli utenti di prova elencati possono collegare
   Drive. Lo scope è solo `drive.file` (non sensibile): non serve la verifica di Google, a meno che tu non
   aggiunga logo o link di branding.
3. **1Password**: deve esserci la chiave di rilascio (`Coffee Diary - Android keystore` e
   `Coffee Diary - Android release key`, vedi `docs/RELEASING.md` §1). Su Play è sia la **chiave di firma**
   sia la **chiave di caricamento** (sezione 9).
4. **Una release GitHub** con il file `google-play-coffee-diary-<versione>.aab` (per esempio
   `google-play-coffee-diary-1.0.0-rc.14.aab`). Ogni file caricato su Play deve avere un `versionCode` nuovo
   (il numero dopo `+` in `pubspec.yaml`): un AAB già caricato non si può ricaricare.

## 1. Creare l'app

Play Console → **Tutte le app** → **Crea app** ("Create app"):

| Campo | Risposta |
|---|---|
| Nome app | `Coffee Diary` |
| Lingua predefinita | **Inglese (Stati Uniti) – en-US** (l'italiano si aggiunge come traduzione, sezione 8) |
| App o gioco | **App** |
| Gratuita o a pagamento | **Gratuita** (attenzione: un'app gratuita non può più diventare a pagamento) |
| Dichiarazioni | spunta le Norme del programma per gli sviluppatori e le leggi sull'esportazione USA |

Poi segui la lista **Dashboard → Configura la tua app** ("Set up your app"): le sezioni 2–8 qui sotto.

## 2. Accesso all'app ("App access")

**Tutte le funzionalità sono disponibili senza accesso speciale** ("All functionality is available without
any access restrictions").

Motivo: nessun account, nessun login. Il backup su Google Drive è facoltativo e usa l'account Google di chi
lo prova; non serve dare credenziali ai revisori.

## 3. Annunci ("Ads")

**No, la mia app non contiene annunci.** Nessun SDK pubblicitario (dipendenze Dart in `pubspec.yaml`:
drift, riverpod, go_router, intl, material_ui, path_provider; Gradle: ML Kit text recognition e Play
services auth).

## 4. Classificazione dei contenuti ("Content rating", questionario IARC)

- Email di contatto: `info@speed224.dev`.
- Categoria: **Tutti gli altri tipi di app** ("All Other App Types"). Non è un gioco, un social, né
  riferimento/notizie/istruzione.
- Rispondi **No** a ogni domanda:
  - violenza, paura, sessualità, linguaggio volgare, umorismo crudo: **No**;
  - droghe illegali, alcol, tabacco (il caffè non rientra): **No**;
  - gioco d'azzardo, anche simulato: **No**;
  - gli utenti possono interagire o scambiarsi contenuti nell'app: **No** (la condivisione di una card
    passa dal menu di sistema di Android, fuori dall'app; non ci sono chat, profili o contenuti pubblici);
  - condivide la posizione dell'utente con altri: **No**;
  - acquisti di beni digitali: **No**;
  - browser web o motore di ricerca senza filtri: **No**;
  - simboli d'odio / contenuti offensivi: **No**.
- Risultato atteso: **PEGI 3, ESRB Everyone, USK 0, IARC 3+**.

## 5. Pubblico di destinazione ("Target audience and content")

- Fasce d'età: **13-15, 16-17 e 18+** (le tre fasce da 13 anni in su). **Non** scegliere nessuna fascia
  sotto i 13 anni.
- "L'app potrebbe attirare involontariamente i bambini?" ("Appeal to children"): **No**.

Perché 13+ va bene: l'app non ha pubblicità e non raccoglie dati, quindi non c'è nulla che le norme
**Famiglie** di Google Play (valgono solo se tra i destinatari ci sono bambini **sotto i 13 anni**)
sarebbero chiamate a controllare. Non essendo un'app per bambini e non attirandoli, quelle norme non si
applicano. Per i 13-17 anni valgono solo le regole generali, già rispettate (nessun annuncio, nessun dato
raccolto, contenuti adatti a tutti: IARC 3+). La fascia dichiarata non blocca i download: serve a Play per
decidere quali norme applicare. Decisione del proprietario (sostituisce il "solo 18+" di
`docs/specs/m11-release.md`, RL10).

## 6. Sicurezza dei dati ("Data safety")

### Risposte

| Domanda | Risposta |
|---|---|
| La tua app raccoglie o condivide uno dei tipi di dati utente richiesti? | **No** |

Con "No" Play salta le domande su crittografia in transito ed eliminazione dei dati e mostra nella scheda
**"Nessun dato raccolto" e "Nessun dato condiviso con terze parti"**. Conferma e invia.

Per Play "raccolta" significa dati trasmessi fuori dal dispositivo **allo sviluppatore o a terzi**. Sono
esclusi: l'elaborazione solo sul dispositivo, i trasferimenti avviati dall'utente (condividi, esporta,
salva) e i backup che l'utente carica direttamente sul **proprio** spazio cloud senza che lo sviluppatore
vi acceda.

### Verifica sul codice (2026-12-03)

| Funzione | Cosa succede | Dove |
|---|---|---|
| Backup su Google Drive (facoltativo, solo Android) | Il file di backup va dal telefono al Drive **dell'utente**, con scope `drive.file` (solo i file creati dall'app). Nessun nostro server. L'email dell'account resta solo sul dispositivo per mostrare dove va il backup. | `android/.../GoogleAuthChannel.kt` (`DRIVE_FILE`), `lib/core/backup/drive_backup.dart` (`www.googleapis.com/drive/v3`) |
| Sincronizza online (solo a mano) | Scarica file JSON pubblici, di base da `https://raw.githubusercontent.com/Speed224/coffee-diary/main/data/` (oggi solo le acque). Richiesta HTTPS GET senza cookie né credenziali, User-Agent generico `CoffeeDiary/<versione>`, `Accept: application/json`. Nessun dato dell'utente inviato; il server vede l'indirizzo IP come per ogni download. | `lib/core/sync/https_fetcher.dart`, `lib/core/sync/sync_ids.dart` |
| Lettura etichette (OCR) | ML Kit Text Recognition con modello incluso nell'app (`com.google.mlkit:text-recognition:16.0.1`): il riconoscimento avviene sul telefono. La telemetria di ML Kit (datatransport verso `*.googleapis.com`) è bloccata nel processo dell'app da un pin che non corrisponde a nessun certificato; il gate di rilascio 1b lo controlla. `ACCESS_NETWORK_STATE` viene dall'SDK. Su iOS si usa Vision di Apple, sul dispositivo. | `android/app/src/main/res/xml/network_security_config.xml`, `tool/release/check_android.sh` |
| Foto delle etichette | Salvate nell'app senza posizione né dati della fotocamera (EXIF rimossi). Scatto tramite l'app Fotocamera di sistema: nessun permesso fotocamera. | `PhotosChannel.kt`, `integration_test/photo_privacy_test.dart` |
| Crash report, statistiche d'uso | **Nessuno**: niente Firebase, Crashlytics, Sentry o analytics tra le dipendenze. | `pubspec.yaml`, `android/app/build.gradle.kts` |
| ID pubblicità | Non usato: il permesso `AD_ID` non c'è e il gate dei permessi lo rifiuterebbe. | `tool/release/android_permissions.txt` |
| Promemoria, timer | Notifiche locali e vibrazione, nulla esce dal telefono. | `ReminderChannel.kt` |
| Condividi card / esporta | Avviati dall'utente tramite il menu di sistema: esenti. | — |

Permessi dichiarati (gate `tool/release/android_permissions.txt`), da spiegare se Play li chiede:
`POST_NOTIFICATIONS` (promemoria valutazione), `VIBRATE` (timer), `INTERNET` (backup Drive facoltativo e
Sincronizza online), `ACCESS_NETWORK_STATE` (SDK ML Kit, invii bloccati),
`DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (androidx, interno).

## 7. Altre dichiarazioni in "Contenuti dell'app" ("App content")

| Sezione | Risposta |
|---|---|
| Norme sulla privacy | `https://speed224.dev/coffee-diary/privacy/` |
| ID pubblicità ("Advertising ID") | **No**, l'app non usa l'ID pubblicità |
| App governative | **No** |
| Funzionalità finanziarie | **La mia app non offre funzionalità finanziarie** (il "costo per tazza" è solo un calcolo sui prezzi inseriti dall'utente) |
| Salute ("Health apps") | **Nessuna funzionalità per la salute** |
| App di notizie | **No** |
| COVID-19 / tracciamento contatti | **Non è un'app di questo tipo** |
| Servizi in primo piano, allarmi esatti, accesso completo a foto/video | Non richiesti: l'app non dichiara questi permessi (il promemoria usa un allarme non esatto) |

## 8. Scheda dello Store ("Main store listing") e impostazioni

**Impostazioni dello Store** ("Store settings"):
- Categoria: **App → Cibo e bevande** ("Food & Drink"); tag: fino a 5 tra quelli proposti, pertinenti
  (caffè, ricette, cucina).
- Dettagli di contatto: email **`info@speed224.dev`**, sito web **`https://speed224.dev/coffee-diary/`**,
  telefono vuoto (facoltativo). Come non commerciante il tuo indirizzo non viene mostrato.

**Scheda principale** in inglese (lingua predefinita). Copia il testo dei file, senza la riga vuota finale:

| Campo | File | Limite |
|---|---|---|
| Nome app | `fastlane/metadata/android/en-US/title.txt` | 30 (oggi 12) |
| Breve descrizione | `fastlane/metadata/android/en-US/short_description.txt` | 80 (oggi 67) |
| Descrizione completa | `fastlane/metadata/android/en-US/full_description.txt` | 4000 (oggi ~410) |
| Icona 512×512 | `fastlane/metadata/android/en-US/images/icon.png` | PNG 32 bit |
| Grafica in primo piano 1024×500 | `fastlane/metadata/android/en-US/images/featureGraphic.png` | — |
| Screenshot telefono (8, 1080×2400) | `fastlane/metadata/android/en-US/images/phoneScreenshots/1.png` … `8.png` | 2–8 |

Poi **Gestisci traduzioni → Aggiungi traduzioni → Italiano (it-IT)** e incolla
`fastlane/metadata/android/it-IT/{title,short_description,full_description}.txt` con gli screenshot di
`fastlane/metadata/android/it-IT/images/phoneScreenshots/`. Icona e grafica sono le stesse per tutte le
lingue.

Gli screenshot si rigenerano con `tool/store/capture_screenshots.sh` (vedi `docs/RELEASING.md` §8).

## 9. Firma dell'app (Play App Signing)

**Decisione del proprietario: la chiave di firma dell'app su Play è la tua chiave di rilascio già esistente**
(quella in 1Password, usata dalla CI e dagli APK di GitHub), caricata con lo strumento PEPK. Non si fa
generare una chiave a Google.

**Fallo prima di caricare il primo AAB.** Quando crei l'app, la Console prepara già da sola una chiave
generata da Google: nella pagina della prima release il riquadro dei miglioramenti dice "Le release sono
firmate da Google Play" e in **Protetto con Play → Firma dell'app** la chiave risulta "In uso" con 0%
installazioni. Va sostituita finché non c'è nessuna release caricata (fatto il 2026-12-03):

1. In **Firma dell'app** premi **"Cambia chiave"** e conferma l'avviso (le conseguenze elencate valgono
   solo se qualcuno ha già installato l'app o se c'erano versioni caricate). Nelle **Preferenze di firma
   dell'app** scegli **"Esporta e carica una chiave dal keystore Java"**. Non lasciare "Consenti a Google
   di gestire e proteggere la tua chiave".
2. Dalla stessa pagina scarica la **chiave pubblica di cifratura di Google** (`encryption_public_key.pem`)
   e **`pepk.jar`** (link nella Console). Mettili in una cartella temporanea.
3. Prendi il keystore da 1Password in una cartella temporanea, **fuori dal repository**, come nella ricetta
   delle build locali firmate (`docs/RELEASING.md` §2):

   ```bash
   T="$(mktemp -d)" && cd "$T"
   op document get "Coffee Diary - Android keystore" --out-file coffee-diary-release.jks
   ```
4. Esporta la chiave cifrata con PEPK. **Segui il comando esatto mostrato dalla Console** (le opzioni
   cambiano nel tempo); alla data di questa guida ha questa forma:

   ```bash
   java -jar pepk.jar \
     --keystore=coffee-diary-release.jks \
     --alias=coffee-diary \
     --output=output.zip \
     --include-cert \
     --rsa-aes-encryption \
     --encryption-key-path=encryption_public_key.pem
   ```
   PEPK chiede la password del keystore e quella della chiave: leggile da 1Password (voce "Coffee Diary -
   Android release key") e digitale al prompt. Non scriverle in file, script, shell history o chat.
5. **Carica `output.zip`** ("Carica file ZIP generato") e premi **Salva**. Dopo qualche secondo la pagina
   mostra la nuova chiave "In uso": controlla che il fingerprint SHA-256 sia
   `EF:ED:42:FF:…:BA:5B:1E:4F`, lo stesso degli APK di GitHub. La chiave generata da Google finisce in
   "Chiavi di firma dell'app precedenti" con 0% installazioni.
6. **Cancella subito** la cartella temporanea (keystore, `output.zip`, chiave pubblica, `pepk.jar`):
   `cd ~ && rm -rf "$T"`. La chiave resta **solo in 1Password**.
7. **Chiave di caricamento** ("upload key"): salta il passo facoltativo "crea una nuova chiave di
   caricamento". Così la chiave di caricamento resta la stessa chiave di rilascio: l'AAB di GitHub è già
   firmato con lei e lo carichi così com'è.

Conseguenze:

- **GitHub e Play hanno la stessa firma.** Le installazioni da Play e gli APK di GitHub si aggiornano a
  vicenda: il telefono attuale del proprietario può passare a Play (installa da Play sopra l'APK di GitHub)
  **senza perdere i dati**. Il fingerprint `ANDROID_CERT_SHA256` nelle note di GitHub vale anche per Play.
- **Il client OAuth Android di Google Drive esistente** (SHA-1 `CF:44:04:DC:...`) **continua a
  funzionare**: lo SHA-1 è quello della stessa chiave. **Non serve un secondo client OAuth** e non c'è
  nulla da cambiare in Google Cloud.
- La scelta è **definitiva** per l'app: la chiave di firma non si cambia dopo il primo caricamento (si può
  solo reimpostare la chiave di caricamento tramite il supporto Play).
- **Mai** mettere la chiave, il keystore o le password altrove (repository, `.env` versionati, chat,
  ticket): solo 1Password e, per pochi minuti, la cartella temporanea.

## 10. Test chiuso (obbligatorio per i nuovi account personali)

Per un account personale creato dopo novembre 2023 Play chiede **almeno 12 tester iscritti per 14 giorni
consecutivi** in un test chiuso prima di poter chiedere la produzione.

1. **Test e rilascio → Test → Test chiuso** → usa il canale "Closed testing - Alpha" o creane uno.
2. **Tester → Crea una mailing list**: l'elenco si chiama "Tester Coffee Diary" e vale per tutte le app
   dell'account. Aggiungi gli indirizzi Gmail (account Google) dei tester: servono un telefono **Android 8 o
   più recente** e un account Google. Metti **15–20 persone** oltre a te: se qualcuno abbandona prima dei
   14 giorni resti sopra 12. Imposta come feedback l'email `info@speed224.dev`. Si può inviare la prima
   revisione anche con il solo tuo indirizzo e aggiungere gli altri dopo: modificare l'elenco non richiede
   una nuova revisione.
3. **Paesi/regioni**: Italia più i paesi dove vivono i tester (chi vive in un paese non incluso non può
   installare).
4. **Crea release** → carica `google-play-coffee-diary-<versione>.aab` dalla release GitHub. Il file pesa
   circa 80 MB, quindi caricalo tu con **Carica**: gli strumenti dell'assistente nel browser arrivano solo a
   10 MB. Prima di caricarlo controlla lo SHA-256 con `SHA256SUMS.txt` della stessa release. Poi nome della
   release (per esempio `1.0.0-rc.14`) → note di rilascio. Per la prima release scrivi una nota di benvenuto
   per i tester ("prima versione di prova, manda i feedback a info@speed224.dev"); per le successive usa i
   file `fastlane/metadata/android/{en-US,it-IT}/changelogs/<versionCode>.txt`, nel formato:
   ```
   <en-US>
   testo inglese
   </en-US>
   <it-IT>
   testo italiano
   </it-IT>
   ```
5. **Salva** la release (passaggio "Visualizza l'anteprima e conferma": controlla che non ci siano errori
   o avvisi), poi vai in **Panoramica della pubblicazione**. Lì la Console esegue i **controlli rapidi**
   (fino a circa 15 minuti); quando dice "Ora le modifiche possono essere inviate per la revisione" premi
   **Invia N modifiche per la revisione**. Il primo invio comprende anche scheda dello Store, impostazioni e
   tutte le dichiarazioni (il 2026-12-03 erano 15 modifiche). La revisione richiede di solito fino a 7
   giorni. Con la "Pubblicazione gestita" disattivata, appena approvato il test diventa visibile ai soli
   tester dell'elenco.
6. Dopo l'approvazione copia il **link di partecipazione** ("Join on Android" / "Join on the web") dalla
   scheda Tester e mandalo ai tester: ognuno apre il link con l'account Google in elenco, accetta e installa
   da Play. Conta l'**iscrizione** per 14 giorni di fila: chiedi di tenerla attiva e di usare l'app
   davvero (estrazioni, timer, backup), così hai feedback da citare nella domanda di produzione.
7. Durante il test puoi caricare nuove rc (ogni volta un `versionCode` nuovo): i 14 giorni non ripartono.

## 11. Accesso alla produzione e rilascio graduale

1. Dopo 14 giorni con almeno 12 tester: **Dashboard → Richiedi accesso alla produzione** ("Apply for
   production"). Il questionario chiede come hai trovato i tester, quanto hanno usato l'app, che feedback
   hai ricevuto e cosa hai cambiato, e se l'app è pronta. Rispondi con i fatti (per esempio le correzioni
   delle rc arrivate dai tester). La risposta arriva di solito entro 7 giorni.
2. Per la produzione usa la versione finale `1.0.0` (tag e release come da `docs/RELEASING.md`), non una rc.
3. **Test e rilascio → Produzione → Crea release** → carica l'AAB di `1.0.0` (o "Promuovi release" dal test
   chiuso) → note di rilascio → **Paesi/regioni**: tutti, oppure inizia da Italia e UE.
4. **Rilascio graduale** ("staged rollout"): se la Console propone la percentuale, parti dal **20%**, poi
   50% e 100% dopo qualche giorno senza problemi (Android vitals, recensioni). Con un problema usa **Interrompi
   rollout** ("Halt rollout") e pubblica una correzione con un nuovo `versionCode`. Se per il primo rilascio
   la percentuale non è disponibile, usala dagli aggiornamenti successivi.
5. Facoltativo: **Pubblicazione gestita** ("Managed publishing") per decidere tu quando le modifiche
   approvate vanno online.
6. Facoltativo: carica il file di mapping R8 (`mapping.txt` dentro `debug-symbols-coffee-diary-<versione>.zip`
   della release GitHub) in **Explorer bundle → Download → Asset** per leggere gli stack dei crash in
   Android vitals.

## 12. Ad ogni aggiornamento

1. Release GitHub nuova (`docs/RELEASING.md`), con `changelogs/<versionCode>.txt` in EN e IT (≤ 500
   caratteri).
2. Carica l'AAB nel canale (test chiuso o produzione), incolla le note, rilascio graduale.
3. Se sono cambiati permessi, dipendenze o funzioni online: ricontrolla la sezione 6 e la pagina privacy.
4. Se cambiano le schermate: rigenera gli screenshot e aggiorna la scheda.

## 13. Pagina privacy: differenze (risolte il 2026-12-03)

La pagina pubblicata è stata aggiornata il 2026-12-03 e ora coincide con il file del repository. La tabella
sotto è lo storico delle differenze corrette.

Confronto del 2026-12-03 tra l'app (testo "Privacy" nelle Impostazioni), `docs/store/privacy-policy.html` e
la pagina pubblicata `https://speed224.dev/coffee-diary/privacy/`:

| # | Differenza | Cosa fare |
|---|---|---|
| 1 | La pagina pubblicata **non menziona "Sincronizza online"** (download di file pubblici da GitHub, il server vede l'IP). L'app e il file nel repository sì. | Aggiungi il paragrafo (EN + IT) dal file del repository e ripubblica. |
| 2 | Contatto: la pagina pubblicata dice `coffee-diary@speed224.dev`; il contatto scelto ora è `info@speed224.dev` (già nel file del repository). | Usa un solo indirizzo, lo stesso inserito nella Console. |
| 3 | La pagina pubblicata dice "I tuoi dati escono dal telefono solo quando scegli tu: condividi, esporti, salvi, backup": con la sincronizzazione esce anche la richiesta di download (senza dati personali). | Coperto dal paragrafo del punto 1. |
| 4 | Data "Last updated 2026-12-01", precedente alla sincronizzazione online. | Aggiorna la data alla ripubblicazione. |

Il resto coincide: nessun dato raccolto, OCR sul dispositivo con diagnostica bloccata, Drive con
`drive.file` e "Scollega Google Drive", backup del telefono, dichiarazione Limited Use delle API Google.
