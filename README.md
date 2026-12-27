<p align="center">
  <img src="branding/loona-icon-1024.png" width="128" alt="Icona di Loona">
</p>

# Loona

Loona è un client per la propria libreria video e per server Emby, con interfaccia scura in vetro, accenti viola e menta e una Home con titolo in evidenza. Dispone del client macOS in Swift e di un client Flutter condiviso per
Windows, Android, Android TV, Fire TV, Sony Bravia e iPad/iOS. I pacchetti vengono prodotti dal workflow
**Loona builds** su GitHub Actions. Le release su `main` includono il pacchetto
macOS universale, lo ZIP Windows x64, l’APK Android universale, l’APK per Sony Bravia e l’IPA iOS senza firma.

## Windows e Android / TV

Il progetto si trova in `platforms/loona_client`. Richiede Flutter 3.35.7.
Per Android servono anche Android SDK 36 e NDK 27.0.12077973. Dalla cartella
del progetto si possono eseguire `flutter pub get`, `flutter test`,
`flutter build windows --release` su Windows e `flutter build apk --release`
per Android. L’APK comprende le architetture ARM a 32 e 64 bit e x64 e supporta
telecomando e avvio dalla schermata TV. Richiede Android 7.0 o successivo.
I dispositivi Fire TV con versioni precedenti non sono compatibili.

Per Sony Bravia viene prodotto anche `Loona-Android-Bravia.apk`. Usa solo le
architetture ARM a 32 e 64 bit, pesa meno ed è pensato per Android TV e Google
TV dei televisori Bravia. Si installa con Downloader, da una chiavetta USB o con
ADB, dopo aver consentito l’installazione da Unknown sources (Sorgenti
sconosciute) nelle impostazioni del televisore. Richiede Android TV 7.0 o
successivo, come i modelli Bravia dal 2016 e quelli più vecchi aggiornati.

Il client condiviso include connessione Emby, navigazione per film e serie,
dettagli, cast, suggerimenti esterni, filmografie e lettore integrato. La
parità con tutte le funzioni del client macOS resta da completare. L’APK di
test prodotto dalla configurazione predefinita Flutter usa una firma di
debug. Per la distribuzione stabile e gli aggiornamenti su Android occorre
una firma di rilascio coerente. Su Android i server devono essere raggiungibili
via HTTPS con la configurazione predefinita del sistema.

## iPad e iOS

Il client Flutter include il progetto `platforms/loona_client/ios` con bundle
`com.antocom.loona` e richiede iOS o iPadOS 13.0 o successivo (iPad Air 2 e
iPad più recenti). L’IPA pubblicato nella release non è firmato: per installarlo
su un iPad occorre firmarlo con il proprio Apple ID, per esempio con Xcode
(aprire `ios/Runner.xcworkspace`, scegliere il proprio team e il dispositivo)
oppure con Sideloadly o AltStore. L’aggiornamento in-app su iOS apre la pagina
della release, perché iOS non consente di installare pacchetti da soli.

## Qualità di riproduzione

Loona preferisce la riproduzione diretta del file originale e seleziona la
sorgente con bitrate maggiore fra quelle riproducibili direttamente. Il client
Flutter usa media_kit con accelerazione hardware quando disponibile e consente
di scegliere le tracce audio e i sottotitoli. Se la riproduzione diretta fallisce,
il lettore richiede una conversione al server.

La qualità effettiva dipende da file, rete, server, decoder, schermo e uscita
audio. HDR, Dolby Vision, audio multicanale e passthrough dipendono dal sistema e
dall’hardware. La conversione può ridurre la qualità. Verifiche su dispositivi
reali restano necessarie per queste uscite.

Client indipendente per la propria libreria video e per server Emby con account autorizzato. L’app è gratuita e usa le funzioni esposte dal server secondo i permessi dell’utente. Non modifica il server né sblocca funzioni a pagamento.

## Funzioni disponibili

- Interfaccia rinnovata su tutte le versioni: palette profonda, pannelli e barre in vetro, voce di menu attiva in una pillola con bagliore, card con cornice e ombra, Home con titolo in evidenza e icona Loona aggiornata.
- Importazione di file e cartelle locali, miniature, ricerca e libreria persistente.
- Riproduzione nativa con controlli macOS, ripresa e stato visto.
- Accesso a un server Emby tramite indirizzo e credenziali, catalogo con copertine e descrizioni.
- Panoramica con sezioni separate per film, serie TV e video personali. Navigazione per serie, stagione ed episodio in ordine numerico.
- Riproduzione dal server, aggiornamento dello stato visto e comunicazione dei progressi.
- Download dei file consentiti dal server per la riproduzione locale.

Il supporto ai formati dipende da AVFoundation e dagli stream offerti dal server. Alcuni file, inclusi molti MKV, possono richiedere conversione sul server. La sessione Emby viene ricordata sul dispositivo. Durante la riproduzione è possibile scegliere audio e sottotitoli, cercare sottotitoli online tramite il server e regolarne la sincronizzazione in millisecondi. I sottotitoli impressi nel video non sono regolabili.

Su Android TV e Fire TV la Home include **Continua a guardare** per riprendere film ed episodi interrotti. Le Preferenze permettono di scegliere menu laterale/superiore, attivare i temi musicali e impostare il limite di streaming TV. La scelta della lingua audio e sottotitoli viene ricordata per le riproduzioni successive; per i sottotitoli sono elencate le tracce testuali esposte da Emby. **Prova transcodifica** richiede al server uno stream più compatibile quando il Direct Play scatta. Prestazioni e audio dei temi dipendono anche da server, rete, tracce disponibili e decoder del dispositivo: la verifica sulla Fire TV resta necessaria.

## Esperienza di riproduzione

Nel player il tasto **Esperienza** (macOS) o l'icona delle impostazioni nella barra in alto (Windows, Android, iOS e TV) apre un pannello unico con le funzioni smart.

- **Memoria intelligente delle tracce**: la lingua audio e dei sottotitoli viene ricordata per singolo titolo, per serie e per genere (per esempio gli anime in giapponese con sottotitoli italiani).
- **Dove ero rimasto**: la ripresa riavvolge di cinque secondi oppure all'inizio della frase del sottotitolo, per dare contesto senza perdere il punto.
- **Velocità con voce intonata**: da 0,5× a 2× mantenendo il tono della voce.
- **Riempi schermo**: taglia le bande nere e usa tutto lo schermo senza distorcere l'immagine.
- **Timeline e salto intelligente**: i capitoli forniti da Emby appaiono sulla barra di avanzamento. Loona propone e, se attivo, esegue il salto di sigla, riepilogo e titoli di coda. Se dopo i titoli c'è una scena, non salta i titoli ma offre di andare direttamente alla scena.
- **Diagnostica**: un pannello in parole semplici mostra origine del flusso, decoder usato, risoluzione, codec, buffer e stato. Su Android spiega anche se la GPU non ha aperto il formato e si usa la decodifica software.
- **Apri link** (macOS, Windows, Android, iOS e TV): dal menu è possibile incollare un link video diretto HTTP o HTTPS (per esempio MP4, HLS o WebDAV) e guardarlo con lo stesso player. Su macOS si apre dal menu **File → Apri link…**, dalla scorciatoia ⌘L o dal pulsante con il simbolo del link; i link recenti restano in elenco.
- **Handoff tra dispositivi** (macOS, Windows, Android, iOS e TV): mentre riproduci, Loona salva sul tuo profilo Emby il titolo e il punto di riproduzione. Sull'altro dispositivo, nella Home, compare un avviso con il nome del dispositivo, il titolo e il minuto corrente; **Riprendi qui** apre lo stesso titolo dal punto indicato. L'avviso si può chiudere e scade dopo 12 ore. L'handoff si attiva o disattiva dal pannello **Esperienza** ed è spento per i titoli già finiti o per i link diretti.
- **Immagine con confronto prima/dopo** (macOS, Windows, Android, iOS e TV): nel pannello **Esperienza** puoi scegliere un preset di colore (Originale, Vivace, Cinema, Notte, Bianco e nero) e attivare **Confronta prima/dopo** per rivedere il video originale senza effetto. La scelta viene salvata nel profilo Emby e passa agli altri dispositivi.
- **Player su TV (Android TV, Fire TV, Bravia)**: i sottotitoli di testo di Emby arrivano come tracce separate, quindi attivarli, cambiarli o spegnerli è immediato e non riapre il video. Spegnere i sottotitoli li toglie davvero. Il telecomando segue un ordine fisso fra i pulsanti (indietro, Esperienza, barra, riproduci, audio, sottotitoli, qualità) e il pulsante a fuoco ha un bagliore chiaro. Un indicatore **Caricamento…** compare durante le attese. Il cambio traccia audio usa la traccia già presente nel file quando il server la riproduce direttamente.
- **Dialog Boost** (macOS, Windows, Android, iOS e TV): nel pannello **Esperienza**, alla voce **Voce**, scegli Spento, Medio o Forte. Loona alza la voce e abbassa i suoni forti per sentire meglio i dialoghi. Su macOS agisce sul suono decodificato di sistema; sugli altri dispositivi usa il filtro audio del player. Sui flussi in conversione o segmentati il filtro può non essere disponibile; la Diagnostica mostra il livello in uso.
- **Allineamento automatico dei sottotitoli** (macOS, Windows, Android, iOS e TV): Loona confronta l'inizio delle battute con l'audio dei primi minuti e sposta i sottotitoli dello scarto misurato. Su macOS l'analisi usa i primi 4 minuti e il pulsante **Allinea automaticamente** è nel pannello **Sincronizza sottotitoli**, dove c'è anche l'opzione **Allinea da solo i file locali**. Su Windows, Android, iOS e TV il pulsante è nel pannello **Sincronizza sottotitoli** e l'opzione nel pannello **Esperienza**; lì l'analisi legge l'audio dei primi 3 minuti con il player in nascosto, quindi usa dati dal server. Funziona con i sottotitoli di testo di Emby (per esempio VTT o SRT).

Il salto dei silenzi, il doppio sottotitolo con traduzione al clic, il Picture-in-Picture evoluto e lo streaming da servizi esterni con estrazione sono pianificati ma non ancora inclusi.

## Integrazione Radarr e Sonarr

Nelle Preferenze macOS, scheda **Dati**, oppure dal menu cataloghi nella navigazione di Windows, Android e TV, configura indirizzo, chiave API, cartella e profilo qualità. La chiave viene conservata nel portachiavi macOS o nell’archivio sicuro della piattaforma. Nei dettagli di film e serie suggeriti non presenti nella libreria è possibile richiedere l’aggiunta rispettivamente a Radarr o Sonarr e avviare la ricerca automatica. Prima dell’inserimento Loona verifica che il titolo non sia già presente.

Le pagine di dettaglio delle serie mostrano anche suggerimenti di serie simili quando disponibili nei cataloghi TMDB, Cinemeta o IMDb locale. La copertura dipende dall’identificazione del titolo e dai generi presenti nella fonte dati.

## Compilazione su GitHub

Il workflow `Loona builds` esegue i test e genera i pacchetti a ogni push su
`main` o `master`, pull request o avvio manuale da **Actions**. I pacchetti sono
disponibili negli artefatti dell’esecuzione. Su `main` e sui tag `v*` il workflow
crea anche una release, se la versione non esiste ancora.

Il pacchetto Android per Bravia contiene solo arm64-v8a e armeabi-v7a, le architetture di tutti i televisori Sony Bravia, e viene usato anche dall’aggiornamento interno sui dispositivi TV.

Il pacchetto è universale per Mac Intel e Apple Silicon e firmato ad hoc. Per distribuire pubblicamente l’app con avvio senza avvisi di Gatekeeper occorrono firma Developer ID e notarizzazione Apple, attualmente non configurate.

## Compilazione locale

Su macOS con Xcode e gli strumenti Swift installati

```sh
swift test
./scripts/package-app.sh
```

L’app e lo ZIP vengono creati in `dist/`.

## Ambito ancora da sviluppare

La parità completa con Emby Premiere richiede anche funzionalità lato server. Restano da sviluppare Live TV e DVR, salto delle sigle, cinema intro, conversioni pianificate, gestione utenti e backup. Le funzionalità amministrative e di elaborazione richiedono un server che le implementi e le autorizzi.

## Riferimenti

- [Matrice delle funzionalità Emby](https://emby.media/support/articles/Premiere-Feature-Matrix.html)
- [Documentazione API Emby](https://dev.emby.media/doc/restapi/)

## Dati IMDb e Rotten Tomatoes

Per i titoli Emby, Loona legge prima dal server le valutazioni community e
critica, i link esterni e il cast. Le valutazioni
sono indicate come Emby perché l’API standard non ne specifica la fonte.
Per i titoli identificabili, il catalogo esterno predefinito Cinemeta fornisce
filmografie e film dello stesso regista, anche fuori dalla libreria. I film
simili sono selezionati per genere. La copertura dipende dai dati del catalogo.

Nelle Preferenze, la scheda **Dati** consente di importare una cartella locale con
`title.basics`, `title.ratings`, `title.crew`, `title.principals` e `name.basics`.
Sono accettati file `.tsv` o `.tsv.gz` provenienti dai [dataset IMDb non commerciali](https://developer.imdb.com/non-commercial-datasets/).
L’importazione richiede spazio su disco e può richiedere tempo. Il catalogo generato
rimane sul Mac. Verificare le [condizioni IMDb](https://help.imdb.com/article/imdb/general-information/can-i-use-imdb-data-in-my-software/G5JTRESSHJBBHTGX)
prima dell’uso. I crediti disponibili sono quelli principali del dataset. I
suggerimenti per genere sono calcolati localmente dai dati importati.

## Catalogo esterno TMDB

In **Preferenze → Dati**, inserisci una [chiave API v3 TMDB](https://www.themoviedb.org/settings/api).
Loona può così mostrare suggerimenti, film dei registi e filmografie di persone
anche quando i titoli non sono nella libreria. Le schede esterne sono
navigabili e indicano la fonte. La riproduzione è disponibile per i titoli
presenti nella libreria. In assenza della chiave restano disponibili il
Cinemeta, il catalogo IMDb importato e i dati forniti da Emby.

This product uses the TMDB API but is not endorsed or certified by TMDB.

Per Rotten Tomatoes la scheda rimanda alla [richiesta di licenza](https://www.rottentomatoes.com/help_desk/licensing).
L’integrazione richiede le specifiche e le condizioni del servizio concesso in licenza.
Non vengono richieste password degli account IMDb o Rotten Tomatoes.

### Avvisi di aggiornamento

Loona controlla l’ultima release pubblica su GitHub all’avvio e periodicamente mentre è aperta. Su macOS, Windows, Android e TV mostra un avviso quando trova una versione più recente. È disponibile anche un controllo manuale. L’avviso permette di consultare la release.

Le versioni precedenti alla 0.6.1 non includono il controllo e richiedono un aggiornamento manuale iniziale. Il controllo richiede una connessione a GitHub. Gli avvisi funzionano con l’app aperta. Le notifiche push a dispositivo inattivo richiedono un servizio di invio dedicato. L’installazione resta gestita dall’utente o dallo store della piattaforma.
