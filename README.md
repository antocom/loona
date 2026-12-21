# Loona per macOS

Client indipendente per la propria libreria video e per server Emby con account autorizzato. L’app è gratuita e usa le funzioni esposte dal server secondo i permessi dell’utente. Non modifica il server né sblocca funzioni a pagamento.

## Funzioni disponibili

- Importazione di file e cartelle locali, miniature, ricerca e libreria persistente.
- Riproduzione nativa con controlli macOS, ripresa e stato visto.
- Accesso a un server Emby tramite indirizzo e credenziali, catalogo con copertine e descrizioni.
- Panoramica con sezioni separate per film, serie TV e video personali. Navigazione per serie, stagione ed episodio in ordine numerico.
- Riproduzione dal server, aggiornamento dello stato visto e comunicazione dei progressi.
- Download dei file consentiti dal server per la riproduzione locale.

Il supporto ai formati dipende da AVFoundation e dagli stream offerti dal server. Alcuni file, inclusi molti MKV, possono richiedere conversione sul server. L’accesso al server viene richiesto a ogni nuova apertura dell’app. Le credenziali non vengono salvate su disco.

## Compilazione su GitHub

Il workflow `macOS build` esegue i test e genera un’app su un runner macOS a ogni push su `main` o `master`, pull request o avvio manuale da **Actions**. Il file `Loona-macOS.zip` è disponibile negli artefatti della esecuzione. Un tag `v*` crea anche una release con lo ZIP.

Il pacchetto è compilato per l’architettura del runner e firmato ad hoc. Per distribuire pubblicamente l’app con avvio senza avvisi di Gatekeeper occorrono firma Developer ID e notarizzazione Apple, attualmente non configurate.

## Compilazione locale

Su macOS con Xcode e gli strumenti Swift installati

```sh
swift test
./scripts/package-app.sh
```

L’app e lo ZIP vengono creati in `dist/`.

## Ambito ancora da sviluppare

La parità completa con Emby Premiere richiede anche funzionalità lato server. Questo primo client non include ancora Live TV e DVR, salto delle sigle, cinema intro, selezione avanzata di audio e sottotitoli, ricerca sottotitoli, conversioni pianificate, gestione utenti e backup. Le funzionalità amministrative e di elaborazione richiedono un server che le implementi e le autorizzi.

## Riferimenti

- [Matrice delle funzionalità Emby](https://emby.media/support/articles/Premiere-Feature-Matrix.html)
- [Documentazione API Emby](https://dev.emby.media/doc/restapi/)
